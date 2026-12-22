"""Dagens spårvagnsturer ur Västtrafiks GTFS (zip från Trafiklab).

Läser zip-filen direkt, rad för rad, och behåller bara spårvagnarna som går
den valda dagen. Turer från dagen före som går efter midnatt tas med,
förskjutna ett dygn bakåt, så att alla tider räknas från dagens midnatt.
"""
import csv
import heapq
import io
import math
import zipfile
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone

# Höjs när bygg_dag ändras, så att servern inte använder en gammal dagsfil.
VERSION = 8
SPARVAGN = {"0"} | {str(t) for t in range(900, 907)}
BUSS = {"3"} | {str(t) for t in range(700, 717)}
TAG = {"2"} | {str(t) for t in range(100, 118)}
BAT = {"4"} | {str(t) for t in range(1000, 1022)} | {"1200"}
# Tåg utan nummer heter "TÅG" i tidtabellen; tågbolaget skiljer dem åt.
TAGNAMN = {"Västtågen": "Tåg", "Öresundståg": "Öresund"}


def linjenamn(route, typer=TAG):
    """Linjens namn på kartan: linjenumret, och för tåg utan nummer tågbolaget.

    typer är slagen på kartan. Tågens nummer finns också bland bussarna (som
    82), och linjerna skiljs åt på namnet. På en karta med fler slag än tåg
    heter därför alla tåg efter tågbolaget.
    """
    if route["route_type"] in TAG and (route["route_short_name"] in ("", "TÅG") or not set(typer) <= TAG):
        return TAGNAMN.get(route.get("route_long_name", ""), "Tåg")
    # Färjorna heter "BÅT" och skiljs åt av sitt långa namn, som Hönöfärjan.
    if route["route_type"] in BAT and route["route_short_name"] in ("", "BÅT"):
        return route.get("route_long_name") or "Båt"
    return route["route_short_name"]


def fordonstyp(route_type):
    return ("sparvagn" if route_type in SPARVAGN else "tag" if route_type in TAG
            else "bat" if route_type in BAT else "buss")
VECKODAG = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

# Lokala meter runt Göteborg, räcker för avstånd inom staden.
LAT0, LON0 = 57.70, 11.97
KX, KY = 111320 * math.cos(math.radians(LAT0)), 110540


def meter(lat, lon):
    return (lon - LON0) * KX, (lat - LAT0) * KY


def stockholm_nu():
    """Svensk tid utan tidszonsdatabas: CET, CEST mellan sista söndagen i mars och oktober."""
    utc = datetime.now(timezone.utc)

    def sista_sondag(manad):
        d = datetime(utc.year, manad, 31, 1, tzinfo=timezone.utc)
        return d - timedelta(days=(d.weekday() + 1) % 7)

    sommar = sista_sondag(3) <= utc < sista_sondag(10)
    return (utc + timedelta(hours=2 if sommar else 1)).replace(tzinfo=None)


def _rader(z, fil):
    with z.open(fil) as f:
        yield from csv.DictReader(io.TextIOWrapper(f, "utf-8-sig"))


def _sek(t):
    h, m, s = map(int, t.split(":"))
    return h * 3600 + m * 60 + s


def _tjanster(z, d):
    ds = d.strftime("%Y%m%d")
    aktiva = {r["service_id"] for r in _rader(z, "calendar.txt")
              if r["start_date"] <= ds <= r["end_date"] and r[VECKODAG[d.weekday()]] == "1"}
    for r in _rader(z, "calendar_dates.txt"):
        if r["date"] == ds:
            (aktiva.add if r["exception_type"] == "1" else aktiva.discard)(r["service_id"])
    return aktiva


def bygg_dag(zip_path, dag, typer=SPARVAGN, ruta=None, bara=None):
    """Dagens turer av de valda slagen, med hållplatser, tider, avstånd längs spåret och form.

    Med ruta (syd, väst, nord, öst) tas bara turer som stannar inom rutan, även
    de som bara stannar en gång där (tåg och expressbussar), så att de syns på
    avgångstavlan. Turen behåller alla sina hållplatser, så att slutstationen
    syns, men "inne" säger vilka som ligger inom rutan. bara(linjenamn, typ, om)
    väljer linjer, när området inte ska ha alla av sina slag. om är tidtabellens
    beskrivning av linjen, som "Ersätter Västtågen".

    Returnerar {"dag", "version", "turer", "former", "stationer", "typer", "vilande", "linje_id",
    "hpl_id"} där varje tur är
    {"linje", "mot", "skyltar", "form", "stopp": [(namn, ankomst, avgång, avstånd)], "inne": [bool]}.
    vilande är linjerna som stannar i området någon av de kommande sju dagarna
    men inte idag, som linjer som bara kör på vardagar, med sina slag.
    linje_id och hpl_id är Västtrafiks nummer på områdets linjer och hållplatser,
    med namnen på kartan; störningarna pekar ut dem så (storning.py).
    """
    z = zipfile.ZipFile(zip_path)
    feed = next(_rader(z, "feed_info.txt"), {}) if "feed_info.txt" in z.namelist() else {}
    routes = {r["route_id"]: r for r in _rader(z, "routes.txt") if r["route_type"] in typer
              and (bara is None or bara(linjenamn(r, typer), fordonstyp(r["route_type"]), r.get("route_desc", "")))}
    linje = {rid: linjenamn(r, typer) for rid, r in routes.items()}
    typ = {linje[rid]: fordonstyp(r["route_type"]) for rid, r in routes.items()}
    idag, igar = _tjanster(z, dag), _tjanster(z, dag - timedelta(days=1))

    # En tur kan gå båda dagarna (samma service_id måndag–fredag). Då tas den med
    # två gånger: dagens, och gårdagens förskjuten ett dygn bakåt.
    turer, veckans = {}, {}
    veckan = set().union(*(_tjanster(z, dag + timedelta(days=n)) for n in range(1, 8)))
    for r in _rader(z, "trips.txt"):
        if r["route_id"] not in linje:
            continue
        forskj = ([0] if r["service_id"] in idag else []) + ([-86400] if r["service_id"] in igar else [])
        if forskj:
            turer[r["trip_id"]] = (r["route_id"], r["shape_id"], forskj)
        elif r["service_id"] in veckan:
            veckans[r["trip_id"]] = r["route_id"]

    stopp = {r["stop_id"]: r for r in _rader(z, "stops.txt")}

    def station(stop_id):
        s = stopp[stop_id]
        return stopp[s["parent_station"]] if s.get("parent_station") else s

    def inom(stop_id):
        s = stopp[stop_id]
        return ruta is None or (ruta[0] <= float(s["stop_lat"]) <= ruta[2] and ruta[1] <= float(s["stop_lon"]) <= ruta[3])

    # stop_times är grupperad per tur. Turer som inte stannar inom rutan släpps
    # direkt, så att inte alla regionens bussar hålls i minnet.
    anrop, forra, andra_dagar = defaultdict(list), None, set()
    for r in _rader(z, "stop_times.txt"):
        tur = r["trip_id"]
        if tur not in turer:
            rid = veckans.get(tur)
            if rid and rid not in andra_dagar and inom(r["stop_id"]):
                andra_dagar.add(rid)
            continue
        if tur != forra:
            if forra and not any(a[6] for a in anrop[forra]):
                del anrop[forra]
            forra = tur
        st_ = station(r["stop_id"])
        anrop[tur].append((int(r["stop_sequence"]), st_["stop_name"],
                           _sek(r["arrival_time"]), _sek(r["departure_time"]),
                           float(r.get("shape_dist_traveled") or 0), r.get("stop_headsign", ""), inom(r["stop_id"]),
                           st_["stop_id"]))
    if forra and not any(a[6] for a in anrop[forra]):
        del anrop[forra]

    behov = {turer[t][1] for t in anrop}
    punkter = defaultdict(list)
    for r in _rader(z, "shapes.txt"):
        if r["shape_id"] in behov:
            x, y = meter(float(r["shape_pt_lat"]), float(r["shape_pt_lon"]))
            punkter[r["shape_id"]].append((int(r["shape_pt_sequence"]), x, y, r.get("shape_dist_traveled") or ""))
    former = {}
    for form, p in punkter.items():
        p.sort()
        if all(d != "" for *_, d in p):
            former[form] = [(x, y, float(d)) for _, x, y, d in p]
        else:  # inga avstånd i filen: räkna själv
            ut, acc = [], 0.0
            for i, (_, x, y, _) in enumerate(p):
                if i:
                    acc += math.dist((x, y), ut[-1][:2])
                ut.append((x, y, acc))
            former[form] = ut

    resultat = []
    for trip_id, a in anrop.items():
        a.sort()
        rid, form, forskjutningar = turer[trip_id]
        for forskj in forskjutningar:
            if a[-1][2] + forskj < 0:  # gårdagens tur som slutade före midnatt
                continue
            resultat.append({
                "linje": linje[rid], "mot": a[-1][1], "form": form,
                "skyltar": list(dict.fromkeys(x[5] for x in a if x[5])) or [a[-1][1]],
                "stopp": [(n, ank + forskj, avg + forskj, d) for _, n, ank, avg, d, *_ in a],
                "inne": [x[6] for x in a],
            })
    resultat.sort(key=lambda t: t["stopp"][0][2])

    # Hållplatserna inom rutan, med läge i meter. Läget tas från den hållplats
    # turerna stannar vid; samma namn finns på flera orter i Västtrafiks område.
    stationer, hpl_id = {}, {}
    for a in anrop.values():
        for x in a:
            if x[6]:
                s = stopp[x[7]]
                hpl_id[x[7]] = x[1]
                stationer[x[1]] = meter(float(s["stop_lat"]), float(s["stop_lon"]))
    korda = {t["linje"] for t in resultat}
    return {"dag": dag.isoformat(), "version": feed.get("feed_version", ""), "turer": resultat,
            "former": former, "stationer": stationer, "typer": typ,
            "vilande": sorted({linje[r] for r in andra_dagar} - korda, key=lambda s: (not s.isdigit(), s.zfill(3))),
            "linje_id": {r: linje[r] for r in sorted({turer[t][0] for t in anrop} | andra_dagar)}, "hpl_id": hpl_id}


class Omvagar:
    """Vägen längs kartans linjer mellan två hållplatser som ingen ritad väg binder
    ihop, till exempel när en linje leds om. Utan den kör fordonet rakt över kartan."""

    MAX = 1.8       # längre omväg än så, jämfört med fågelvägen, och det får bli rakt
    NARA = 12       # så nära går en linje förbi en hållplats som den inte stannar vid

    def __init__(self, layout, pos):
        # Hållplatser är (namn, x, y): samma namn kan finnas på två ställen på kartan.
        self.vagar = defaultdict(dict)      # från -> till -> (längd, punkter)
        for nyckel, pts in layout["hopp"].items():
            _, a, b = nyckel.split("|")
            if not pos.get(a) or not pos.get(b):
                continue
            p = list(zip(pts[::2], pts[1::2]))
            a = (a, *min(pos[a], key=lambda s: math.dist(s, p[0])))
            b = (b, *min(pos[b], key=lambda s: math.dist(s, p[-1])))
            self._lagg(a, b, p)
            forra, start = a, 0
            for i, q, s in self._forbi(p, pos, a, b):
                self._lagg(forra, s, p[start:i + 1] + [q] if forra == a else [fran] + p[start:i + 1] + [q])
                forra, start, fran = s, i + 1, q
            if forra != a:
                self._lagg(forra, b, [fran] + p[start:])

    def _lagg(self, a, b, p):
        langd = sum(math.dist(u, v) for u, v in zip(p, p[1:]))
        for x, y, q in ((a, b, p), (b, a, p[::-1])):
            if y not in self.vagar[x] or langd < self.vagar[x][y][0]:
                self.vagar[x][y] = (langd, q)

    def _forbi(self, p, pos, a, b):
        """Hållplatserna som vägen p går förbi, i ordning: (bit, punkt på vägen, hållplats)."""
        x0, x1 = min(x for x, _ in p) - self.NARA, max(x for x, _ in p) + self.NARA
        y0, y1 = min(y for _, y in p) - self.NARA, max(y for _, y in p) + self.NARA
        ut = []
        for namn, lagen in pos.items():
            for sx, sy in lagen:
                s = (namn, sx, sy)
                if not (x0 <= sx <= x1 and y0 <= sy <= y1) or s in (a, b):
                    continue
                bast = None
                for i, ((ux, uy), (vx, vy)) in enumerate(zip(p, p[1:])):
                    l2 = (vx - ux) ** 2 + (vy - uy) ** 2
                    t = min(1, max(0, ((sx - ux) * (vx - ux) + (sy - uy) * (vy - uy)) / l2)) if l2 else 0
                    q = (ux + t * (vx - ux), uy + t * (vy - uy))
                    d = math.dist(q, (sx, sy))
                    if d <= self.NARA and (bast is None or d < bast[0]):
                        bast = (d, i, t, q)
                if bast:
                    ut.append((bast[1], bast[2], bast[3], s))
        return [(i, q, s) for i, _, q, s in sorted(ut)]

    def mellan(self, a, b):
        """Punkterna från a till b, eller None om omvägen blir för lång."""
        rakt = math.dist(a[1:], b[1:])
        ko, klar = [(0, a, None)], {}
        while ko:
            d, x, fran = heapq.heappop(ko)
            if x in klar:
                continue
            klar[x] = fran
            if x == b:
                break
            for y, (langd, _) in self.vagar.get(x, {}).items():
                if y not in klar and d + langd <= rakt * self.MAX:
                    heapq.heappush(ko, (d + langd, y, x))
        if b not in klar:
            return None
        delar, x = [], b
        while klar[x] is not None:
            delar.append(self.vagar[klar[x]][x][1])
            x = klar[x]
        punkter = [p for d in reversed(delar) for p in d]
        return [v for i, p in enumerate(punkter) if i == 0 or p != punkter[i - 1] for v in p]


def klientdata(dag, layout):
    """Det sidan behöver: linjer, namn, vägar längs kartan och turerna med tider.

    Turernas ordning är densamma som i dag["turer"], så realtiden kan peka ut en
    tur med dess index.
    """
    farger = {l["namn"]: l for l in layout["linjer"]}
    linjer = sorted({t["linje"] for t in dag["turer"]}, key=lambda s: (not s.isdigit(), s.zfill(3)))
    pos = defaultdict(list)
    for n, x, y in layout["stationer"]:
        pos[n].append((x, y))
    namn = sorted({n for n, _, _ in layout["stationer"]} | {t["mot"] for t in dag["turer"]}
                  | {s[0] for t in dag["turer"] for s in t["stopp"]})
    namn_idx = {n: i for i, n in enumerate(namn)}

    hopp, hopp_idx, omvagar = [], {}, Omvagar(layout, pos)

    def hopp_for(l, a, b):
        nyckel = f"{l}|{a}|{b}"
        if nyckel not in hopp_idx:
            pts = layout["hopp"].get(nyckel)
            if pts is None and pos.get(a) and pos.get(b):  # längs andra linjer, annars rakt
                p, q = min(((p, q) for p in pos[a] for q in pos[b]), key=lambda pq: math.dist(*pq))
                pts = omvagar.mellan((a, *p), (b, *q)) or [p[0], p[1], q[0], q[1]]
            if pts is None:
                hopp_idx[nyckel] = -1
            else:
                hopp.append(pts)
                hopp_idx[nyckel] = len(hopp) - 1
        return hopp_idx[nyckel]

    turer = []
    for t in dag["turer"]:
        st = t["stopp"]
        tider, forra = [], st[0][2]
        for _, ank, avg, _ in st:
            tider += [ank - forra, avg - ank]
            forra = avg
        inne = t.get("inne") or [True] * len(st)
        turer.append([linjer.index(t["linje"]), namn_idx[t["mot"]], st[0][2],
                      [hopp_for(t["linje"], a[0], b[0]) if i and j else -1
                       for a, b, i, j in zip(st, st[1:], inne, inne[1:])],
                      [namn_idx[s[0]] for s in st], tider])
    return {
        "dag": dag["dag"], "version": dag["version"], "storlek": layout["storlek"],
        "linjebredd": layout.get("linjebredd", 4.4),
        "linjer": [{"namn": l, "farg": farger.get(l, {}).get("farg", "#8a97a6"),
                    "text": farger.get(l, {}).get("text", "#0b1016"),
                    "typ": dag.get("typer", {}).get(l, "sparvagn")} for l in linjer],
        # Linjer som kör andra dagar men inte idag. De syns gråa i linjeraden.
        "vilande": [{"namn": l, "farg": farger.get(l, {}).get("farg", "#8a97a6"),
                     "text": farger.get(l, {}).get("text", "#0b1016"),
                     "typ": dag.get("typer", {}).get(l, "sparvagn")} for l in dag.get("vilande", [])],
        "namn": namn,
        "stationer": [[namn_idx[n], x, y] for n, x, y in layout["stationer"]],
        "hopp": hopp,
        "strackor": layout.get("strackor", []),
        # Hållplatsernas riktiga lägen, så att appen kan hitta den närmaste.
        "geo": [[namn_idx[n], round(y / KY + LAT0, 5), round(x / KX + LON0, 5)]
                for n, (x, y) in sorted(dag["stationer"].items()) if n in namn_idx],
        "turer": turer,
    }
