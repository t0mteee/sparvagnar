"""Kartan: sidan, dagens tidtabell och Västtrafiks positioner, för flera områden.

Körs i Docker på servern (se docker-compose.yml). Håller nycklarna på
serversidan. Bara standardbiblioteket, ingen pip.

  GET /                     sidan (web/index.html, läses per anrop)
  GET /manifest.webmanifest och /ikon-*.png   för att lägga sidan på hemskärmen
  GET /karta.svg?omrade=    områdets karta
  GET /api/dag?omrade=      dagens turer, vägar och linjer
  GET /api/live?omrade=     senaste positionerna, kopplade till turerna
  GET /api/storningar?omrade=   trafikstörningarna som gäller nu (se storning.py)
  GET /api/avgangar?omrade=&hallplats=   nästa avgångar, för appens widget (se avgangar.py)
  GET /api/hitta?hallplats=  andra kartor med hållplatsen (samma=1: med samma nummer,
                            linje=: som har linjen), eller ?lat=&lon=
  GET /api/status           vad servern håller på med, per område
  GET /api/karta?omrade=    kartan som vektordata, för appen (se vektor.py)
  GET /api/platser, /api/resa, /api/resa/detaljer   reseplanering (se resa.py)

omrade är en nyckel i omraden.py: goteborg (spårvagnarna, standard),
goteborg-buss, goteborg-express, kungsbacka och så vidare. Tidtabellen hämtas från
Trafiklab högst en gång per dygn, och morgondagens turer räknas fram sent på
kvällen så att de finns vid midnatt.
Positionerna hämtas var 5:e sekund, men bara för områden som någon har öppna,
och störningarna var femte minut, bara när någon har ett område öppet.
"""
import concurrent.futures
import gzip
import hashlib
import json
import math
import os
import re
import sys
import threading
import time
import traceback
import urllib.parse
import urllib.request
import zipfile
from datetime import date, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import avgangar  # noqa: E402
import realtid  # noqa: E402
import resa  # noqa: E402
import storning  # noqa: E402
import tidtabell  # noqa: E402
from omraden import OMRADEN  # noqa: E402
from vektor import vektor  # noqa: E402

ROT = Path(__file__).resolve().parent.parent
DATA = Path(os.environ.get("DATA", ROT / "data"))
PORT = int(os.environ.get("PORT", "8125"))
VT_NYCKEL = os.environ.get("VASTTRAFIK_KEY", "")
VT_HEMLIGHET = os.environ.get("VASTTRAFIK_SECRET", "")
TL_NYCKEL = os.environ.get("TRAFIKLAB_KEY", "")
ZIP = DATA / "vt.zip"
INTERVALL = 5
FEL_NYCKEL = "VASTTRAFIK_KEY och VASTTRAFIK_SECRET saknas i .env."
TITTAR_S = 60          # så länge efter senaste anropet räknas sidan som öppen
FARSK_S = 25           # så gamla positioner visas utan att sidan får veta att något är fel
KVALL = 22             # från den timmen görs morgondagens turer i ordning
STANDARD = "goteborg"
# Filer i web/ som serveras som de är. Bara de här, så att inget annat i
# mappen kan hämtas.
STATISKA = {"/manifest.webmanifest": "application/manifest+json", "/ikon-180.png": "image/png",
            "/ikon-192.png": "image/png", "/ikon-512.png": "image/png"}
# Sidans typsnitt med sina licenser (SIL Open Font License).
STATISKA |= {f"/typsnitt/{namn}.woff2": "font/woff2" for namn in (
    "barlow-condensed-500", "barlow-condensed-600", "barlow-condensed-700", "martian-mono-400", "martian-mono-600")}
STATISKA |= {f"/typsnitt/OFL-{namn}.txt": "text/plain; charset=utf-8" for namn in ("barlow-condensed", "martian-mono")}
# Sidans kod. Läses per anrop, och webbläsaren frågar alltid om den har ändrats,
# så att sidan och reseplaneringen aldrig är från olika versioner.
KOD = {"/": ("index.html", "text/html; charset=utf-8"), "/index.html": ("index.html", "text/html; charset=utf-8"),
       "/resa.js": ("resa.js", "text/javascript; charset=utf-8")}

lager = threading.Lock()
VT = realtid.Vasttrafik(VT_NYCKEL, VT_HEMLIGHET) if VT_NYCKEL and VT_HEMLIGHET else None
RESOR = resa.Resor(VT_NYCKEL, VT_HEMLIGHET, vt=VT)
AVGANGAR = avgangar.Avgangar(RESOR)
STORNINGAR = storning.Storningar(VT) if VT else None


class Omrade:
    """Ett områdes karta, dagens tidtabell och senaste positioner."""

    def __init__(self, nyckel, conf):
        self.nyckel, self.conf = nyckel, conf
        mapp = ROT / conf["layout"]
        # Kartan och layouten läses en gång, tillsammans, och får ett gemensamt
        # versionsnummer. Sidan hämtar kartan med versionen i adressen, så att en
        # gammal kopia i webbläsarens cache aldrig kan blandas med nya vagnlägen.
        # Den packas också en gång; det tar för lång tid att göra per anrop.
        karta = (mapp / "karta.svg").read_bytes()
        text = (mapp / "layout.json").read_bytes()
        self.layout = json.loads(text)
        self.version = hashlib.sha1(karta + text).hexdigest()[:12]
        self.karta_etag = f'"{self.version}"'
        self.karta = gzip.compress(karta)
        self.vektor = gzip.compress(json.dumps(dict(vektor(karta), version=self.version),
                                               ensure_ascii=False, separators=(",", ":")).encode())
        self.station_namn = {n for n, _, _ in self.layout["stationer"]}
        rutor = [conf["ruta"]] if conf.get("ruta") else conf["positioner"]
        self.ruta = (min(r[0] for r in rutor), min(r[1] for r in rutor),
                     max(r[2] for r in rutor), max(r[3] for r in rutor))
        # Kommunkartornas rutor går in i varandra. hemma är den del där "Där jag är"
        # ska leda till just den här kartan.
        self.hemma = conf.get("hemma") or self.ruta
        self.slag = {tidtabell.fordonstyp(t) for t in conf["typer"]}
        self.dag = None          # intern dagsdata
        self.linjer = {}         # dagens linjer med färger, efter namn
        self.dag_id = None       # vilka turer det är: datum och en summa av innehållet
        self.klient = None       # gzippad JSON till sidan
        self.matchning = None
        self.live = {"vagnar": [], "tid": 0}
        self.storningar = []
        self.storning_id = ""    # en summa av listan, tom när den är tom
        self.tittare = 0.0
        self.status = {"tidtabell": "startar", "realtid": "väntar"}


# Ett område utan layout (inte byggd än) visas inte.
OMR = {k: Omrade(k, c) for k, c in OMRADEN.items() if (ROT / c["layout"] / "layout.json").exists()}
LISTA = [[k, o.conf["namn"]] for k, o in OMR.items()]
# Kartorna som går över många kommuner. "Där jag är" ska leda till kommunens egen
# karta, så appen får inte deras rutor, och de kommer sist i /api/hitta.
VIDA = {"tag", "goteborg-express"}
RUTOR = {k: list(o.hemma) for k, o in OMR.items() if k not in VIDA}
# En expressbuss som inte är ritad på en karta får färgen från sin egen karta.
FASTA_FARGER = ({l["namn"]: l["farg"] for l in OMR["goteborg-express"].layout["linjer"]}
                if "goteborg-express" in OMR else {})


def logg(*a):
    print(tidtabell.stockholm_nu().strftime("%H:%M:%S"), *a, flush=True)


def dolj(text):
    """Felmeddelanden syns på sidan, som kan vara öppen för alla: aldrig en nyckel i dem."""
    for hemligt in (VT_NYCKEL, VT_HEMLIGHET, TL_NYCKEL):
        if hemligt:
            text = text.replace(hemligt, "…")
    return text


def satt_status(omr, **kw):
    with lager:
        omr.status.update({k: dolj(v) if isinstance(v, str) else v for k, v in kw.items()})


# ---------- Tidtabellen ----------

def tidtabell_fel(omr, e):
    """Felet syns i /api/status. Har området redan turer fortsätter det med dem."""
    satt_status(omr, tidtabell_fel=str(e))
    if not omr.klient:
        satt_status(omr, tidtabell=f"fel: {e}")


class Gtfs:
    """När Trafiklab får frågas igen efter ett misslyckat försök.

    Trafiklab tillåter 60 hämtningar på 30 dagar, så pausen fördubblas för varje
    försök i rad som inte går, från fem minuter till fyra timmar.
    """
    KORT, LANG = 300, 4 * 3600
    nasta, paus = 0.0, KORT


def hamta_gtfs():
    """Hämtar Västtrafiks GTFS från Trafiklab om filen saknas eller är äldre än 20 timmar.

    Går det inte behålls den gamla filen, som räcker flera veckor framåt.
    """
    if not TL_NYCKEL or time.time() < Gtfs.nasta:
        return
    if zipfile.is_zipfile(ZIP) and time.time() - ZIP.stat().st_mtime < 20 * 3600:
        return
    logg("hämtar tidtabellen från Trafiklab")
    for omr in OMR.values():
        if not omr.klient:
            satt_status(omr, tidtabell="hämtar från Trafiklab")
    req = urllib.request.Request(f"https://opendata.samtrafiken.se/gtfs/vt/vt.zip?key={TL_NYCKEL}",
                                 headers={"Accept-Encoding": "gzip"})
    tmp = ZIP.with_suffix(".tmp")
    try:
        with urllib.request.urlopen(req, timeout=300) as r, open(tmp, "wb") as f:
            kalla = gzip.GzipFile(fileobj=r) if r.headers.get("Content-Encoding") == "gzip" else r
            while bit := kalla.read(1 << 20):
                f.write(bit)
        if not zipfile.is_zipfile(tmp):
            raise ValueError("filen från Trafiklab är inte hel")
        tmp.replace(ZIP)
    except Exception as e:
        tmp.unlink(missing_ok=True)
        Gtfs.nasta, Gtfs.paus = time.time() + Gtfs.paus, min(Gtfs.LANG, Gtfs.paus * 2)
        logg("tidtabellen gick inte att hämta:", dolj(repr(e)))
        for omr in OMR.values():
            tidtabell_fel(omr, e)
        return
    Gtfs.nasta, Gtfs.paus = 0.0, Gtfs.KORT
    for omr in OMR.values():
        satt_status(omr, tidtabell_fel=None)
    logg("tidtabellen hämtad,", ZIP.stat().st_size // 1_000_000, "MB")


def dagsfil(omr, dag):
    return DATA / f"dag-{omr.nyckel}-v{tidtabell.VERSION}-{dag.isoformat()}.json.gz"


def aktuell_fil(fil):
    """Om dagsfilen finns och är gjord ur den tidtabell som ligger på disken."""
    return fil.exists() and fil.stat().st_mtime >= ZIP.stat().st_mtime


def bygg(omr, dag):
    """Räknar fram områdets turer en dag och sparar dem på disken."""
    logg(f"bygger tidtabellen för {omr.conf['namn']} {dag}")
    t0 = time.time()
    d = tidtabell.bygg_dag(ZIP, dag, omr.conf["typer"], omr.conf["ruta"], omr.conf.get("bara"))
    # Skrivs färdig vid sidan om, så att ett strömavbrott inte lämnar en halv fil.
    fil = dagsfil(omr, dag)
    tmp = fil.with_suffix(".tmp")
    with gzip.open(tmp, "wt", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
    tmp.replace(fil)
    logg(f"tidtabellen för {omr.conf['namn']} {dag}: {len(d['turer'])} turer på {time.time() - t0:.0f} s")
    return d


def dagens_turer(omr, dag):
    fil = dagsfil(omr, dag)
    if aktuell_fil(fil):
        try:
            with gzip.open(fil, "rt", encoding="utf-8") as f:
                d = json.load(f)
            d["former"] = {k: [tuple(p) for p in v] for k, v in d["former"].items()}
            d["stationer"] = {k: tuple(v) for k, v in d["stationer"].items()}
            return d
        except (OSError, EOFError, ValueError, KeyError) as e:
            logg(f"{fil.name} går inte att läsa, bygger om den:", repr(e))
    if not omr.klient:
        satt_status(omr, tidtabell=f"bygger {dag}")
    return bygg(omr, dag)


def stada(dag):
    """dag-<område>-v<ver>-ÅÅÅÅ-MM-DD.json.gz; äldre än i förrgår tas bort."""
    grans = (dag - timedelta(days=2)).isoformat()
    for gammal in DATA.glob("dag-*.json.gz"):
        m = re.search(r"(\d{4}-\d{2}-\d{2})\.json\.gz$", gammal.name)
        if m and m.group(1) < grans:
            gammal.unlink()


def satt_dag(omr, idag):
    """Byter områdets turer till dagens, om det inte redan är gjort."""
    with lager:
        aktuell = omr.dag and omr.dag["dag"]
    if aktuell == idag.isoformat():
        return
    d = dagens_turer(omr, idag)
    k = dict(tidtabell.klientdata(d, omr.layout, FASTA_FARGER), layout=omr.version, omrade=omr.nyckel,
             omraden=LISTA, omradeRutor=RUTOR)
    # Realtiden pekar ut turerna med deras nummer i listan. Numret på dagen säger
    # vilken lista det är, så att sidan märker om den har en annan.
    summa = hashlib.sha1(json.dumps(k, ensure_ascii=False, separators=(",", ":")).encode()).hexdigest()[:10]
    k["id"] = f"{idag.isoformat()}-{summa}"
    klient = gzip.compress(json.dumps(k, ensure_ascii=False, separators=(",", ":")).encode())
    matchning = realtid.Matchning(d, k["id"], omr.conf.get("bara"))
    with lager:
        omr.dag, omr.dag_id, omr.klient, omr.matchning = d, k["id"], klient, matchning
        omr.linjer = {l["namn"]: l for l in k["vilande"] + k["linjer"]}
    satt_status(omr, tidtabell=f"{idag}, version {d['version']}, {len(d['turer'])} turer")


def tidtabell_varv(forsokt):
    """Ett varv: hämta filen om det är dags, byt till dagens turer och förbered morgondagens."""
    DATA.mkdir(parents=True, exist_ok=True)
    hamta_gtfs()
    if not ZIP.exists():
        if not TL_NYCKEL:
            for omr in OMR.values():
                satt_status(omr, tidtabell="ingen tidtabell: TRAFIKLAB_KEY saknas i .env")
        return
    for omr in OMR.values():
        try:
            satt_dag(omr, tidtabell.stockholm_nu().date())
        except Exception as e:
            logg(f"tidtabellen för {omr.conf['namn']}:", repr(e))
            traceback.print_exc()
            tidtabell_fel(omr, e)
    kvall = tidtabell.stockholm_nu()
    stada(kvall.date())
    if kvall.hour < KVALL:
        return
    imorgon = kvall.date() + timedelta(days=1)
    for omr in OMR.values():
        if tidtabell.stockholm_nu().date() >= imorgon:
            return      # midnatt hann passera: dagens turer går först
        nyckel = (omr.nyckel, imorgon, ZIP.stat().st_mtime)
        if nyckel in forsokt or aktuell_fil(dagsfil(omr, imorgon)):
            continue
        forsokt.add(nyckel)     # ett försök per kväll; går det inte görs det om vid midnatt
        try:
            bygg(omr, imorgon)
        except Exception as e:
            logg(f"morgondagens tidtabell för {omr.conf['namn']}:", repr(e))


def till_nasta_varv(nu):
    """Sekunder till nästa varv: en minut, men aldrig förbi midnatt."""
    return max(1, min(60, 86401 - (nu.hour * 3600 + nu.minute * 60 + nu.second)))


def tidtabell_loop():
    forsokt = set()
    while True:
        try:
            tidtabell_varv(forsokt)
        except Exception as e:
            logg("tidtabellen:", dolj(repr(e)))
            traceback.print_exc()
        time.sleep(till_nasta_varv(tidtabell.stockholm_nu()))


# ---------- Realtiden ----------

def sekunder_in(dag, nu):
    """Sekunder efter midnatt den dag turerna gäller. Strax efter midnatt kan de
    fortfarande vara gårdagens, och då räknas tiden vidare förbi 24."""
    dygn = (nu.date() - date.fromisoformat(dag)).days
    return dygn * 86400 + nu.hour * 3600 + nu.minute * 60 + nu.second + nu.microsecond / 1e6


def realtid_loop():
    if not VT:
        for omr in OMR.values():
            satt_status(omr, realtid=FEL_NYCKEL)
        return
    paus = {k: INTERVALL for k in OMR}
    nasta = {k: 0.0 for k in OMR}
    pagaende = set()
    plock = threading.Lock()

    def uppdatera(omr, matchning):
        start = time.time()
        try:
            linjer = sorted(set(matchning.dag["linje_id"].values())) if omr.conf.get("egna_linjer") else ()
            vagnar = VT.positioner(omr.conf["positioner"], omr.conf["lagen"], linjer)
            nu = sekunder_in(matchning.dag["dag"], tidtabell.stockholm_nu())
            ut = matchning.matcha(vagnar, nu)
            with lager:
                omr.live = {"vagnar": ut, "tid": time.time(), "nu": round(nu, 1), "dag": matchning.dag["dag"],
                            "dagid": matchning.id}
            satt_status(omr, realtid=f"{len(ut)} vagnar, {sum(1 for v in ut if v['tur'] >= 0)} kopplade",
                        realtid_fel=None)
            ny_paus = INTERVALL
        except Exception as e:
            logg(f"realtiden för {omr.conf['namn']}:", repr(e))
            satt_status(omr, realtid_fel=str(e))
            ny_paus = min(60, paus[omr.nyckel] * 2)
        with plock:
            paus[omr.nyckel] = ny_paus
            nasta[omr.nyckel] = start + ny_paus
            pagaende.discard(omr.nyckel)

    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        while True:
            nu = time.time()
            for omr in OMR.values():
                with lager:
                    tittar = nu - omr.tittare < TITTAR_S
                    matchning = omr.matchning
                if not tittar or not matchning:
                    satt_status(omr, realtid="vilar, ingen tittar" if matchning else "väntar på tidtabellen")
                    continue
                with plock:
                    if omr.nyckel in pagaende or nu < nasta[omr.nyckel]:
                        continue
                    pagaende.add(omr.nyckel)
                pool.submit(uppdatera, omr, matchning)
            time.sleep(0.5)


# ---------- Störningarna ----------

def satt_storningar(omr, lista):
    text = json.dumps(lista, ensure_ascii=False, sort_keys=True)
    with lager:
        omr.storningar, omr.storning_id = lista, hashlib.sha1(text.encode()).hexdigest()[:10] if lista else ""


def storning_varv(raknat):
    """Hämtar när det är dags, och räknar om listan för de områden någon tittar på.

    raknat är vad listorna räknades ur sist. Tiden är med i den, eftersom
    störningar börjar och slutar. Ett område som ingen tittar på töms, så att
    nästa som öppnar det inte först får se gamla störningar.
    """
    nu = time.time()
    with lager:
        oppna = {k for k, o in OMR.items() if nu - o.tittare < TITTAR_S}
    if oppna and nu >= STORNINGAR.nasta:
        STORNINGAR.hamta()
    for k, omr in OMR.items():
        with lager:
            dag, dag_id = omr.dag, omr.dag_id
        if k not in oppna or not dag:
            if raknat.pop(k, None):
                satt_storningar(omr, [])
            satt_status(omr, storningar=STORNINGAR.fel or "vilar, ingen tittar")
            continue
        ur = (STORNINGAR.hamtad, STORNINGAR.fel, dag_id, int(nu // 30))
        if raknat.get(k) == ur:
            continue
        lista = STORNINGAR.for_omrade(dag["linje_id"], dag["hpl_id"], "tag" in omr.slag)
        satt_storningar(omr, lista)
        satt_status(omr, storningar=STORNINGAR.fel or f"{len(lista)} just nu")
        raknat[k] = ur


def storning_loop():
    if not STORNINGAR:
        for omr in OMR.values():
            satt_status(omr, storningar=FEL_NYCKEL)
        return
    raknat = {}
    while True:
        try:
            storning_varv(raknat)
        except Exception as e:
            logg("störningarna:", dolj(repr(e)))
            traceback.print_exc()
        time.sleep(2)


# ---------- Avgångarna till widgeten ----------

def nasta_avgangar(omr, fraga, ip):
    hallplats = urllib.parse.parse_qs(fraga).get("hallplats", [""])[0]
    if hallplats not in omr.station_namn:
        return 404, {"fel": "Hållplatsen finns inte på kartan."}
    with lager:
        dag, linjer = omr.dag, omr.linjer
    if not dag:
        return 503, {"fel": "Dagens tidtabell görs i ordning."}
    midnatt = time.time() - sekunder_in(dag["dag"], tidtabell.stockholm_nu())
    return 200, AVGANGAR.lista(dag, linjer, hallplats, midnatt, ip)


# ---------- Sök område ----------

def _avstand_ruta(lat, lon, ruta):
    """Avstånd i meter från en punkt till närmaste punkt i rutan (0 om inuti)."""
    clat = min(max(lat, ruta[0]), ruta[2])
    clon = min(max(lon, ruta[1]), ruta[3])
    return math.dist(tidtabell.meter(lat, lon), tidtabell.meter(clat, clon))


def hitta_omraden(fraga):
    """Hittar områden utifrån hållplatsnamn eller koordinater, utan att ladda tidtabeller."""
    f = {k: v[0] for k, v in urllib.parse.parse_qs(fraga).items()}
    if "hallplats" in f:
        namn = f["hallplats"].strip()
        kort = namn.split(", ")[0]
        exkl = f.get("exkl", "")
        slag, linje = f.get("slag", ""), f.get("linje", "")
        if not namn:
            return 200, {"omraden": []}
        # Samma namn finns på flera orter. Med samma=1 ska det vara samma hållplats
        # som på kartan exkl, med Västtrafiks nummer.
        nummer = None
        if "samma" in f:
            with lager:
                dagar = {k: o.dag["hpl_id"] if o.dag else {} for k, o in OMR.items()}
            nummer = {g for g, n in dagar.get(exkl, {}).items() if n == namn}
        traffar = []
        for idx, (k, o) in enumerate(OMR.items()):
            if k == exkl or nummer is not None and not any(dagar[k].get(g) == namn for g in nummer):
                continue
            # Den som följer en buss ska till en karta som har linjen. Tågen heter
            # olika på kartorna, men finns alla på tågkartan.
            if linje and slag != "tag" and linje not in o.linjer:
                continue
            if namn in o.station_namn or kort in o.station_namn:
                prio = 0 if (not slag or slag in o.slag) else 1
                tag_prio = 0 if (slag == "tag" and k == "tag") else 1
                traffar.append((prio, tag_prio, idx, k, o.conf["namn"]))
        traffar.sort()
        return 200, {"omraden": [[k, n] for _, _, _, k, n in traffar]}
    if "lat" in f and "lon" in f:
        try:
            lat, lon = float(f["lat"]), float(f["lon"])
        except ValueError:
            return 400, {"fel": "Fel på platsen."}
        traffar = []
        for idx, (k, o) in enumerate(OMR.items()):
            avst = _avstand_ruta(lat, lon, o.hemma)
            if avst <= 15000:
                mitt_lat, mitt_lon = (o.hemma[0] + o.hemma[2]) / 2, (o.hemma[1] + o.hemma[3]) / 2
                mitt = math.dist(tidtabell.meter(lat, lon), tidtabell.meter(mitt_lat, mitt_lon))
                traffar.append((1 if k in VIDA else 0, round(avst), 0 if avst == 0 and k == STANDARD else 1, round(mitt), idx, k, o.conf["namn"]))
        traffar.sort()
        return 200, {"omraden": [[k, n] for *_, k, n in traffar]}
    return 400, {"fel": "Ange hallplats eller lat och lon."}


# ---------- Webben ----------

class Handler(BaseHTTPRequestHandler):
    timeout = 60        # en uppkoppling som inte säger något släpps

    def log_message(self, *a):
        pass

    def end_headers(self):
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "strict-origin-when-cross-origin")
        super().end_headers()

    def klient_ip(self):
        return (self.headers.get("CF-Connecting-IP")
                or (self.headers.get("X-Forwarded-For") or "").split(",")[0].strip()
                or self.client_address[0])

    def skicka(self, kod, data, typ, gz=False, cache="no-store", etag=None):
        inm = (self.headers.get("If-None-Match") or "").removeprefix("W/").strip()
        if etag and inm == etag:
            self.send_response(304)
            self.send_header("ETag", etag)
            self.send_header("Cache-Control", cache)
            self.send_header("Vary", "Accept-Encoding")
            self.end_headers()
            return
        if not gz and len(data) > 2000 and "gzip" in self.headers.get("Accept-Encoding", ""):
            data, gz = gzip.compress(data), True
        elif gz and "gzip" not in self.headers.get("Accept-Encoding", ""):
            data, gz = gzip.decompress(data), False
        self.send_response(kod)
        self.send_header("Content-Type", typ)
        self.send_header("Cache-Control", cache)
        self.send_header("Vary", "Accept-Encoding")
        if etag:
            self.send_header("ETag", etag)
        if gz:
            self.send_header("Content-Encoding", "gzip")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def json(self, kod, obj):
        self.skicka(kod, json.dumps(obj, ensure_ascii=False).encode(), "application/json; charset=utf-8")

    def do_GET(self):
        vag, _, fraga = self.path.partition("?")
        omr = OMR.get(urllib.parse.parse_qs(fraga).get("omrade", [STANDARD])[0])
        if vag in KOD:
            fil, typ = KOD[vag]
            data = (ROT / "web" / fil).read_bytes()
            self.skicka(200, data, typ, cache="no-cache", etag=f'"{hashlib.sha1(data).hexdigest()[:12]}"')
        elif vag in STATISKA:
            # Typsnitten ändras aldrig utan nytt namn.
            self.skicka(200, (ROT / "web" / vag[1:]).read_bytes(), STATISKA[vag],
                        cache=f"max-age={86400 * (365 if vag.endswith('.woff2') else 1)}")
        elif vag == "/api/status":
            with lager:
                self.json(200, {k: dict(o.status, tittare_for_s=round(time.time() - o.tittare) if o.tittare else None)
                                for k, o in OMR.items()})
        elif vag == "/api/hitta":
            kod, svar = hitta_omraden(fraga)
            self.json(kod, svar)
        elif vag in resa.VAGAR:
            kod, svar = RESOR.svara(vag, fraga, ip=self.klient_ip())
            self.json(kod, svar)
        elif omr is None:
            self.json(404, {"fel": "området finns inte"})
        elif vag == "/karta.svg":
            self.skicka(200, omr.karta, "image/svg+xml", gz=True, cache="public, max-age=3600", etag=omr.karta_etag)
        elif vag == "/api/karta":
            self.skicka(200, omr.vektor, "application/json; charset=utf-8", gz=True,
                        cache="public, max-age=3600", etag=omr.karta_etag)
        elif vag == "/api/dag":
            with lager:
                klient, etag, status = omr.klient, f'"{omr.dag_id}"', omr.status["tidtabell"]
            if klient:
                self.skicka(200, klient, "application/json; charset=utf-8", gz=True,
                            cache="public, no-cache", etag=etag)
            else:
                # Sidan visar texten för den som tittar; detaljerna står i /api/status.
                self.json(503, {"fel": "Dagens tidtabell går inte att hämta just nu."
                                if status.startswith(("fel", "ingen")) else "Dagens tidtabell görs i ordning."})
        elif vag == "/api/avgangar":
            kod, svar = nasta_avgangar(omr, fraga, self.klient_ip())
            self.json(kod, svar)
        elif vag == "/api/storningar":
            with lager:
                svar = {"id": omr.storning_id, "lista": omr.storningar}
            self.json(200, svar)
        elif vag == "/api/live":
            with lager:
                omr.tittare = time.time()
                live, status, aktuell = dict(omr.live), dict(omr.status), omr.dag_id
                live["storningar"] = omr.storning_id     # ny summa: hämta /api/storningar
            live["alder"] = round(time.time() - live["tid"], 1) if live["tid"] else None
            # Ett enstaka misslyckat anrop märks inte: positionerna räcker en stund.
            # Detaljerna står i /api/status.
            gamla = live["alder"] is None or live["alder"] > FARSK_S
            live["fel"] = "Västtrafik svarar inte just nu." if gamla and (status.get("realtid_fel") or not VT) else None
            live["layout"], live["aktuell"] = omr.version, aktuell
            self.json(200, live)
        else:
            self.json(404, {"fel": "finns inte"})

    do_HEAD = do_GET


if __name__ == "__main__":
    threading.Thread(target=tidtabell_loop, daemon=True).start()
    threading.Thread(target=realtid_loop, daemon=True).start()
    threading.Thread(target=storning_loop, daemon=True).start()
    logg(f"kartan på port {PORT}, områden: {', '.join(o.conf['namn'] for o in OMR.values())}")
    ThreadingHTTPServer(("", PORT), Handler).serve_forever()
