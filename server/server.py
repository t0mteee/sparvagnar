"""Kartan: sidan, dagens tidtabell och Västtrafiks positioner, för flera områden.

Körs i Docker på servern (se docker-compose.yml). Håller nycklarna på
serversidan. Bara standardbiblioteket, ingen pip.

  GET /                     sidan (web/index.html, läses per anrop)
  GET /manifest.webmanifest och /ikon-*.png   för att lägga sidan på hemskärmen
  GET /karta.svg?omrade=    områdets karta
  GET /api/dag?omrade=      dagens turer, vägar och linjer
  GET /api/live?omrade=     senaste positionerna, kopplade till turerna
  GET /api/status           vad servern håller på med, per område
  GET /api/karta?omrade=    kartan som vektordata, för appen (se vektor.py)
  GET /api/platser, /api/resa, /api/resa/detaljer   reseplanering (se resa.py)

omrade är en nyckel i omraden.py: goteborg (spårvagnarna, standard),
goteborg-buss, kungsbacka, boras och så vidare. Tidtabellen hämtas från
Trafiklab högst en gång per dygn.
Positionerna hämtas var 5:e sekund, men bara för områden som någon har öppna.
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
from datetime import timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import realtid  # noqa: E402
import resa  # noqa: E402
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
STANDARD = "goteborg"
# Filer i web/ som serveras som de är. Bara de här, så att inget annat i
# mappen kan hämtas.
STATISKA = {"/manifest.webmanifest": "application/manifest+json", "/ikon-180.png": "image/png",
            "/ikon-192.png": "image/png", "/ikon-512.png": "image/png",
            "/resa.js": "text/javascript; charset=utf-8"}

lager = threading.Lock()
VT = realtid.Vasttrafik(VT_NYCKEL, VT_HEMLIGHET) if VT_NYCKEL and VT_HEMLIGHET else None
RESOR = resa.Resor(VT_NYCKEL, VT_HEMLIGHET, vt=VT)


class Omrade:
    """Ett områdes karta, dagens tidtabell och senaste positioner."""

    def __init__(self, nyckel, conf):
        self.nyckel, self.conf = nyckel, conf
        mapp = ROT / conf["layout"]
        # Kartan och layouten läses en gång, tillsammans, och får ett gemensamt
        # versionsnummer. Sidan hämtar kartan med versionen i adressen, så att en
        # gammal kopia i webbläsarens cache aldrig kan blandas med nya vagnlägen.
        self.karta = (mapp / "karta.svg").read_bytes()
        text = (mapp / "layout.json").read_bytes()
        self.layout = json.loads(text)
        self.version = hashlib.sha1(self.karta + text).hexdigest()[:12]
        self.karta_etag = f'"{self.version}"'
        self.vektor = gzip.compress(json.dumps(dict(vektor(self.karta), version=self.version),
                                               ensure_ascii=False, separators=(",", ":")).encode())
        self.station_namn = {n for n, _, _ in self.layout["stationer"]}
        rutor = [conf["ruta"]] if conf.get("ruta") else conf["positioner"]
        self.ruta = (min(r[0] for r in rutor), min(r[1] for r in rutor),
                     max(r[2] for r in rutor), max(r[3] for r in rutor))
        self.slag = {tidtabell.fordonstyp(t) for t in conf["typer"]}
        self.dag = None          # intern dagsdata
        self.dag_etag = None
        self.klient = None       # gzippad JSON till sidan
        self.matchning = None
        self.live = {"vagnar": [], "tid": 0}
        self.tittare = 0.0
        self.status = {"tidtabell": "startar", "realtid": "väntar"}


# Ett område utan layout (inte byggd än) visas inte.
OMR = {k: Omrade(k, c) for k, c in OMRADEN.items() if (ROT / c["layout"] / "layout.json").exists()}
LISTA = [[k, o.conf["namn"]] for k, o in OMR.items()]
RUTOR = {k: list(o.ruta) for k, o in OMR.items()}
LISTA_HASH = hashlib.sha1(json.dumps([LISTA, RUTOR], ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:6]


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

def hamta_gtfs():
    """Hämtar Västtrafiks GTFS från Trafiklab om filen saknas eller är äldre än 20 timmar."""
    if not TL_NYCKEL:
        return
    if ZIP.exists() and time.time() - ZIP.stat().st_mtime < 20 * 3600:
        return
    logg("hämtar tidtabellen från Trafiklab")
    for omr in OMR.values():
        satt_status(omr, tidtabell="hämtar från Trafiklab")
    req = urllib.request.Request(f"https://opendata.samtrafiken.se/gtfs/vt/vt.zip?key={TL_NYCKEL}",
                                 headers={"Accept-Encoding": "gzip"})
    tmp = ZIP.with_suffix(".tmp")
    with urllib.request.urlopen(req, timeout=300) as r, open(tmp, "wb") as f:
        kalla = gzip.GzipFile(fileobj=r) if r.headers.get("Content-Encoding") == "gzip" else r
        while bit := kalla.read(1 << 20):
            f.write(bit)
    tmp.replace(ZIP)
    logg("tidtabellen hämtad,", ZIP.stat().st_size // 1_000_000, "MB")


def bygg(omr, dag):
    cache = DATA / f"dag-{omr.nyckel}-v{tidtabell.VERSION}-{dag.isoformat()}.json.gz"
    if cache.exists() and cache.stat().st_mtime >= ZIP.stat().st_mtime:
        with gzip.open(cache, "rt", encoding="utf-8") as f:
            d = json.load(f)
        d["former"] = {k: [tuple(p) for p in v] for k, v in d["former"].items()}
        d["stationer"] = {k: tuple(v) for k, v in d["stationer"].items()}
        return d
    logg(f"bygger tidtabellen för {omr.conf['namn']} {dag}")
    satt_status(omr, tidtabell=f"bygger {dag}")
    t0 = time.time()
    d = tidtabell.bygg_dag(ZIP, dag, omr.conf["typer"], omr.conf["ruta"], omr.conf.get("bara"))
    with gzip.open(cache, "wt", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
    # dag-<område>-v<ver>-ÅÅÅÅ-MM-DD.json.gz; äldre än i förrgår tas bort.
    grans = (dag - timedelta(days=2)).isoformat()
    for gammal in DATA.glob("dag-*.json.gz"):
        m = re.search(r"(\d{4}-\d{2}-\d{2})\.json\.gz$", gammal.name)
        if m and m.group(1) < grans:
            gammal.unlink()
    logg(f"tidtabellen för {omr.conf['namn']} {dag}: {len(d['turer'])} turer på {time.time() - t0:.0f} s")
    return d


def tidtabell_loop():
    while True:
        for omr in OMR.values():
            try:
                DATA.mkdir(parents=True, exist_ok=True)
                hamta_gtfs()
                if not ZIP.exists():
                    satt_status(omr, tidtabell="ingen tidtabell: TRAFIKLAB_KEY saknas i .env")
                    continue
                idag = tidtabell.stockholm_nu().date()
                with lager:
                    aktuell = omr.dag and omr.dag["dag"]
                if aktuell != idag.isoformat():
                    d = bygg(omr, idag)
                    k = dict(tidtabell.klientdata(d, omr.layout), layout=omr.version, omrade=omr.nyckel,
                             omraden=LISTA, omradeRutor=RUTOR)
                    klient = gzip.compress(json.dumps(k, ensure_ascii=False, separators=(",", ":")).encode())
                    dag_etag = f'"{idag.isoformat()}-{omr.version}-{LISTA_HASH}"'
                    with lager:
                        omr.dag, omr.dag_etag, omr.klient, omr.matchning = d, dag_etag, klient, realtid.Matchning(d)
                    satt_status(omr, tidtabell=f"{idag}, version {d['version']}, {len(d['turer'])} turer")
            except Exception as e:
                logg(f"tidtabellen för {omr.conf['namn']}:", repr(e))
                traceback.print_exc()
                satt_status(omr, tidtabell=f"fel: {e}")
        time.sleep(60)


# ---------- Realtiden ----------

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
            vagnar = VT.positioner(omr.conf["positioner"], omr.conf["lagen"])
            nu_dt = tidtabell.stockholm_nu()
            nu = nu_dt.hour * 3600 + nu_dt.minute * 60 + nu_dt.second + nu_dt.microsecond / 1e6
            ut = matchning.matcha(vagnar, nu)
            with lager:
                omr.live = {"vagnar": ut, "tid": time.time(), "nu": round(nu, 1), "dag": matchning.dag["dag"]}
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
        slag = f.get("slag", "")
        if not namn:
            return 200, {"omraden": []}
        traffar = []
        for idx, (k, o) in enumerate(OMR.items()):
            if k == exkl:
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
            avst = _avstand_ruta(lat, lon, o.ruta)
            if avst <= 15000:
                mitt_lat, mitt_lon = (o.ruta[0] + o.ruta[2]) / 2, (o.ruta[1] + o.ruta[3]) / 2
                mitt = math.dist(tidtabell.meter(lat, lon), tidtabell.meter(mitt_lat, mitt_lon))
                traffar.append((1 if k == "tag" else 0, round(avst), 0 if avst == 0 and k == STANDARD else 1, round(mitt), idx, k, o.conf["namn"]))
        traffar.sort()
        return 200, {"omraden": [[k, n] for *_, k, n in traffar]}
    return 400, {"fel": "Ange hallplats eller lat och lon."}


# ---------- Webben ----------

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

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
        self.wfile.write(data)

    def json(self, kod, obj):
        self.skicka(kod, json.dumps(obj, ensure_ascii=False).encode(), "application/json; charset=utf-8")

    def do_GET(self):
        vag, _, fraga = self.path.partition("?")
        omr = OMR.get(urllib.parse.parse_qs(fraga).get("omrade", [STANDARD])[0])
        if vag in ("/", "/index.html"):
            self.skicka(200, (ROT / "web" / "index.html").read_bytes(), "text/html; charset=utf-8")
        elif vag in STATISKA:
            self.skicka(200, (ROT / "web" / vag[1:]).read_bytes(), STATISKA[vag], cache="max-age=86400")
        elif vag == "/api/status":
            with lager:
                self.json(200, {k: dict(o.status, tittare_for_s=round(time.time() - o.tittare)) for k, o in OMR.items()})
        elif vag == "/api/hitta":
            kod, svar = hitta_omraden(fraga)
            self.json(kod, svar)
        elif vag in resa.VAGAR:
            kod, svar = RESOR.svara(vag, fraga, ip=self.klient_ip())
            self.json(kod, svar)
        elif omr is None:
            self.json(404, {"fel": "området finns inte"})
        elif vag == "/karta.svg":
            self.skicka(200, omr.karta, "image/svg+xml", cache="public, max-age=3600", etag=omr.karta_etag)
        elif vag == "/api/karta":
            self.skicka(200, omr.vektor, "application/json; charset=utf-8", gz=True,
                        cache="public, max-age=3600", etag=omr.karta_etag)
        elif vag == "/api/dag":
            with lager:
                klient, etag = omr.klient, omr.dag_etag
            if klient:
                self.skicka(200, klient, "application/json; charset=utf-8", gz=True,
                            cache="public, max-age=300", etag=etag)
            else:
                self.json(503, {"fel": omr.status["tidtabell"]})
        elif vag == "/api/live":
            with lager:
                omr.tittare = time.time()
                live, status = dict(omr.live), dict(omr.status)
            live["fel"] = status.get("realtid_fel") or (None if VT else FEL_NYCKEL)
            live["alder"] = round(time.time() - live["tid"], 1) if live["tid"] else None
            live["layout"] = omr.version
            self.json(200, live)
        else:
            self.json(404, {"fel": "finns inte"})


if __name__ == "__main__":
    threading.Thread(target=tidtabell_loop, daemon=True).start()
    threading.Thread(target=realtid_loop, daemon=True).start()
    logg(f"kartan på port {PORT}, områden: {', '.join(o.conf['namn'] for o in OMR.values())}")
    ThreadingHTTPServer(("", PORT), Handler).serve_forever()
