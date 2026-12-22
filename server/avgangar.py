"""Nästa avgångar från en hållplats, för appens widget.

  GET /api/avgangar?omrade=&hallplats=   de närmaste avgångarna från hållplatsen

Kartan och avgångstavlan räknar själva ut avgångarna ur dagens turer. En widget
får bara vara igång några sekunder i taget, så den behöver ett litet, färdigt
svar. Tiderna kommer från Västtrafiks Planera Resa v4. Efter det sista
Västtrafik svarar med, och när Västtrafik inte svarar, tar dagens tidtabell vid.
"""
import re
import threading
import time
from datetime import datetime

from tidtabell import TAGNAMN

SPANN = 240              # så många minuter framåt frågas Västtrafik om
ANTAL = 100              # och högst så många avgångar
CACHE_S = 45
FEL_S = 30               # så länge används bara tidtabellen när Västtrafik inte svarar
GLES = 3                 # färre än så: fråga om hela nästa dygn, till exempel sent på kvällen
GLES_CACHE_S = 900
MAX_CACHE = 200
MAX_RADER = 60


def _epok(s):
    """Västtrafiks tid, med sju decimaler på sekunderna, som sekunder sedan 1970."""
    try:
        return datetime.fromisoformat(re.sub(r"\.\d+", "", s).replace("Z", "+00:00")).timestamp()
    except (TypeError, ValueError):
        return None


def rensa(skylt):
    """Bussarnas skylt i realtiden har ofta ", Påstigning fram" efter målet."""
    return ", ".join(d for d in (skylt or "").split(", ") if not d.startswith("Påstigning"))


def forenkla(r):
    """En avgång från Västtrafik, eller None om den är inställd eller saknar tid."""
    sj = r.get("serviceJourney") or {}
    linje = sj.get("line") or {}
    plan = _epok(r.get("plannedTime"))
    if r.get("isCancelled") or plan is None:
        return None
    beraknad = _epok(r.get("estimatedTime"))
    return {"gid": linje.get("gid"), "nr": linje.get("shortName") or linje.get("designation"), "namn": linje.get("name"),
            "slag": linje.get("transportMode"), "mot": rensa(sj.get("direction")),
            "plan": plan, "tid": plan if beraknad is None else beraknad, "live": beraknad is not None}


def linjenamn(a, linje_id, linjer):
    """Linjens namn på områdets karta, eller None om den inte är med där."""
    if a["gid"] in linje_id:
        return linje_id[a["gid"]]
    if a["slag"] == "train":       # ett annat tågbolags nummer på samma tåg
        return next((n for n in (a["nr"], TAGNAMN.get(a["namn"]), "Tåg") if n in linjer), None)
    return None


class Avgangar:
    def __init__(self, resor):
        self.resor = resor
        self.cache = {}         # (hållplatsens gid, minuter): (gäller till, svar)
        self.lock = threading.Lock()

    def _hamta(self, gid, minuter, antal, sparas, ip):
        """(avgångar, tiden de räcker till), eller None när Västtrafik inte svarar."""
        nyckel = (gid, minuter)
        with self.lock:
            hit = self.cache.get(nyckel)
        if hit and time.time() < hit[0]:
            return hit[1]
        try:
            self.resor.kolla_takt(ip)
        except Exception:  # noqa: BLE001
            return None         # för många frågor från samma håll: bara tidtabellen, och inget sparas åt andra
        try:
            lista = self.resor.fraga(f"/stop-areas/{gid}/departures", {
                "timeSpanInMinutes": minuter, "limit": antal, "maxDeparturesPerLineAndDirection": 30}).get("results") or []
            rader = [a for a in map(forenkla, lista) if a]
            slut = time.time() + minuter * 60
            if len(lista) >= antal and rader:
                slut = max(a["plan"] for a in rader)
            svar = (rader, slut)
        except Exception as e:  # noqa: BLE001
            print("avgångar:", repr(e), flush=True)
            svar, sparas = None, FEL_S
        with self.lock:
            if len(self.cache) >= MAX_CACHE:
                nu = time.time()
                self.cache = {k: v for k, v in self.cache.items() if v[0] > nu}
                if len(self.cache) >= MAX_CACHE:
                    self.cache.clear()
            self.cache[nyckel] = (time.time() + sparas, svar)
        return svar

    def lista(self, dag, linjer, hallplats, midnatt, ip=""):
        """Avgångarna från en hållplats på områdets karta, i tidsordning.

        dag är områdets dagsdata, linjer dess linjer med färger och midnatt när
        dagen började, i sekunder sedan 1970.
        """
        nu = time.time()
        gider = sorted(g for g, n in dag["hpl_id"].items() if n == hallplats)[:3]
        rader, slut, live = [], nu - 20, bool(gider)

        def rad(linje, mot, plan, tid, ar_live):
            l = linjer.get(linje) or {}
            return {"linje": linje, "farg": l.get("farg", "#8a97a6"), "text": l.get("text", "#0b1016"),
                    "typ": l.get("typ", "sparvagn"), "mot": mot, "plan": round(plan), "tid": round(tid), "live": ar_live}

        def fran_vasttrafik(minuter, antal, sparas):
            svar = [self._hamta(g, minuter, antal, sparas, ip) for g in gider]
            if not svar or None in svar:
                return None
            ut = []
            for a in (a for s in svar for a in s[0]):
                linje = linjenamn(a, dag["linje_id"], linjer)
                if linje and a["tid"] >= nu - 20:
                    ut.append(rad(linje, a["mot"], a["plan"], a["tid"], a["live"]))
            return ut, min(s[1] for s in svar)

        svar = fran_vasttrafik(SPANN, ANTAL, CACHE_S)
        if svar:
            rader, slut = svar
        else:
            live = False
        senare = self.ur_tidtabellen(dag, hallplats, midnatt, slut, rad)
        if live and len(rader) + len(senare) < GLES:
            if svar := fran_vasttrafik(1439, 20, GLES_CACHE_S):
                senare = [r for r in svar[0] if r["plan"] > slut]
        rader += senare
        rader.sort(key=lambda r: (r["tid"], r["linje"]))
        return {"hallplats": hallplats, "tid": round(nu), "live": live, "avgangar": rader[:MAX_RADER]}

    @staticmethod
    def ur_tidtabellen(dag, hallplats, midnatt, fran, rad):
        ut = []
        for t in dag["turer"]:
            inne, stopp = t.get("inne"), t["stopp"]
            for i, s in enumerate(stopp[:-1]):
                if s[0] == hallplats and midnatt + s[2] > fran and (not inne or inne[i]):
                    ut.append(rad(t["linje"], t["mot"], midnatt + s[2], midnatt + s[2], False))
        return ut
