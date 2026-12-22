"""Trafikstörningar från Västtrafiks API Störning v1, sorterade per område.

Ett anrop ger alla störningar i hela Västra Götaland, även kommande. De hämtas
var femte minut medan någon har en karta öppen, och delas sedan upp på
områdena. En störning hör till ett område när den gäller en linje eller en
hållplats där. Det avgörs av Västtrafiks nummer på linjer (9011…) och
hållplatser (9021…), som är desamma i tidtabellen. Linje 1 finns i flera
städer, så namnet räcker inte.

Sidan och appen får bara det som gäller just nu. Det mesta kallar Västtrafik
"slight", även indragna linjer och tåg som ersätts med buss, så allvaret säger
bara i vilken ordning de visas och hur de märks ut.

Nyckeln måste ha tillgång till Störning v1 i Västtrafiks utvecklarportal. Utan
den svarar Västtrafik 403, och då visas inga störningar.
"""
import json
import re
import time
import urllib.error
import urllib.request
from datetime import datetime

from realtid import API

INTERVALL_S = 300
GAMMAL_S = 1800        # går det inte att hämta nya gäller de gamla så här länge
NEKAD_S = 600          # paus när nyckeln saknar tillgång
MAX_KARTA = 8          # gäller störningen fler hållplatser än så är det linjen som märks ut
MAX_LISTA = 60
TILLS_VIDARE_S = 365 * 86400
ALLVAR = {"severe": "stor", "normal": "vanlig", "slight": "liten"}
ORDNING = {"stor": 0, "vanlig": 1, "liten": 2}
NEKAD = "nyckeln saknar tillgång: lägg till API:et Störning v1 i Västtrafiks utvecklarportal"


def _sek(s):
    try:
        return datetime.fromisoformat(re.sub(r"\.\d+", "", s).replace("Z", "+00:00")).timestamp()
    except (TypeError, ValueError):
        return None


def _station(gid):
    """Hållplatsens nummer för ett av dess lägen: 9022014001760011 hör till 9021014001760000."""
    gid = str(gid or "")
    return f"9021{gid[4:13]}000" if re.fullmatch(r"9022\d{12}", gid) else gid


def _text(s):
    return "\n".join(rad for rad in (" ".join(r.split()) for r in (s or "").splitlines()) if rad)


def _unika(namn):
    return list(dict.fromkeys(namn))


def galler(s, nu):
    """Om störningen pågår nu och är värd att visa."""
    start, slut = _sek(s.get("startTime")), _sek(s.get("endTime"))
    return (s.get("severity") in ALLVAR and bool(_text(s.get("title")) or _text(s.get("description")))
            and (start is None or start <= nu) and (slut is None or nu < slut))


def forenkla(s, linjer, hallplatser, tag, nu):
    """Störningen som området ska visa den, eller None om den inte hör dit.

    linjer och hallplatser är områdets nummer och namn. tag säger om kartan har
    tåg: tågbolagen har egna nummer, så ett tåg hör dit om hållplatsen gör det.
    """
    berorda = s.get("affectedLines") or []
    vara = [l for l in berorda if str(l.get("gid")) in linjer]
    punkter = {str(p.get("gid")): str(p.get("stopAreaGid") or _station(p.get("gid")))
               for p in s.get("affectedStopPoints") or []}
    # Bara hållplatserna för de egna linjerna, om Västtrafik säger vilka de är.
    egna = [g for l in vara for g in l.get("affectedStopPointGids") or []]
    stationer = [punkter.get(str(g)) or _station(g) for g in egna] if egna else list(punkter.values())
    hpl = _unika(hallplatser[g] for g in stationer if g in hallplatser)
    if berorda and not vara and not (tag and hpl and any(l.get("defaultTransportModeCode") == "train" for l in berorda)):
        return None
    if not vara and not hpl:
        return None
    # Hållplatser på en annan del av linjen, utanför kartan. Ett stort stopp där
    # märks även här, men inte en hållplats som har flyttats.
    if stationer and not hpl and s["severity"] != "severe":
        return None
    rubrik, text = _text(s.get("title")), _text(s.get("description"))
    # För småsaker som en flyttad hållplats räknar Västtrafik ofta upp grannarna
    # också. Då märks bara de som nämns i rubriken ut på kartan.
    namnda = [h for h in hpl if re.search(rf"(?<!\w){re.escape(h)}(?!\w)", rubrik, re.I)] if s["severity"] == "slight" else []
    slut = _sek(s.get("endTime"))
    return {
        "id": str(s.get("situationNumber") or rubrik), "allvar": ALLVAR[s["severity"]],
        "rubrik": rubrik or text.split("\n")[0], "text": "" if text == rubrik else text,
        "fran": _sek(s.get("startTime")), "till": slut if slut and slut - nu < TILLS_VIDARE_S else None,
        "linjer": _unika(linjer[str(l["gid"])] for l in vara), "hpl": hpl,
        # Hållplatserna som märks ut på kartan.
        "karta": namnda or (hpl if len(hpl) <= MAX_KARTA else []),
    }


class Storningar:
    def __init__(self, vt):
        self.vt = vt
        self.alla, self.hamtad = [], 0.0
        self.nasta, self.paus = 0.0, 60
        self.fel = None

    def _anrop(self):
        for forsok in range(2):
            req = urllib.request.Request(f"{API}/ts/v1/traffic-situations", headers={
                "Authorization": f"Bearer {self.vt._token()}", "Accept": "application/json"})
            try:
                with urllib.request.urlopen(req, timeout=30) as r:
                    return json.load(r)
            except urllib.error.HTTPError as e:
                if e.code != 401 or forsok:
                    raise
                self.vt.nollstall_token()

    def hamta(self):
        """Hämtar alla störningar. Går det inte står det i fel, och de gamla är kvar en stund."""
        nu = time.time()
        try:
            svar = self._anrop()
            if not isinstance(svar, list):
                raise ValueError("oväntat svar")
            self.alla, self.hamtad, self.fel = [s for s in svar if isinstance(s, dict)], nu, None
            self.nasta, self.paus = nu + INTERVALL_S, 60
        except Exception as e:  # noqa: BLE001
            if isinstance(e, urllib.error.HTTPError) and e.code == 403:
                # Får nyckeln tillgång senare gäller det bara nya token.
                self.vt.nollstall_token()
                self.fel, self.nasta = NEKAD, nu + NEKAD_S
            else:
                self.fel, self.nasta = f"fel: {e}", nu + self.paus
                self.paus = min(NEKAD_S, self.paus * 2)

    def for_omrade(self, linjer, hallplatser, tag=False, nu=None):
        """Det som pågår i ett område nu, de stora störningarna först och sedan de senaste."""
        nu = time.time() if nu is None else nu
        if nu - self.hamtad > GAMMAL_S:
            return []
        lista = [f for s in self.alla if galler(s, nu) and (f := forenkla(s, linjer, hallplatser, tag, nu))]
        lista.sort(key=lambda f: (ORDNING[f["allvar"]], -(f["fran"] or 0), f["id"]))
        return lista[:MAX_LISTA]
