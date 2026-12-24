"""Områdena sidan visar: var sin karta, sina slags fordon och sin ruta.

ruta (syd, väst, nord, öst) avgränsar området; turer som går ut ur den
ritas bara inom den. Utan ruta tas linjerna med i sin helhet. positioner är
rutorna Västtrafiks positioner hämtas för; ett anrop ger högst 200 fordon, och
får en ruta fler delas den (realtid.py). bara(linjenamn, typ, om) väljer linjer
när området inte ska ha alla av sina slag; fordon på andra linjer visas inte
heller. egna_linjer hämtar bara positionerna för linjerna i tidtabellen, när
de är få i en stor ruta. Rutorna följer ungefär kommunerna och går in i varandra
i kanterna. hemma är en snävare ruta för "Där jag är", där två kartor annars
delar på samma plats.

Ordningen är ordningen i menyn på sidan och i appen.
"""
import re

import tidtabell

BUSS_TAG = tidtabell.BUSS | tidtabell.TAG
BUSS_BAT = tidtabell.BUSS | tidtabell.BAT


def stadsbuss(namn, typ, om=""):
    """Göteborgs egna bussar (16–99) och båtarna. Regionbussarna med tre
    siffror hör till grannkommunerna, X-linjerna har en egen karta, och
    E-linjerna (som 4E) ersätter spårvagnar bara en tid. Bussen som ersätter
    Västtåget 86 heter också 86 och skulle annars ritas som stadsbussen 86."""
    return typ != "buss" or (bool(re.fullmatch(r"\d+", namn)) and 16 <= int(namn) <= 99
                             and not om.startswith("Ersätter"))


def expressbuss(namn, typ, om=""):
    """Expressbussarna genom Göteborg (X1, X2 och så vidare) och flygbussen."""
    return typ == "buss" and bool(re.fullmatch(r"X\d+|FLYG", namn))


def inte_skolbuss(namn, typ, om=""):
    """Linjerna 900–999 kör till och från skolor, bara skoldagar."""
    return typ != "buss" or not re.fullmatch(r"9\d\d", namn)


def omrade(namn, layout, ruta, typer=BUSS_TAG, lagen=("bus", "train"), bara=inte_skolbuss, **extra):
    return dict(namn=namn, layout=layout, typer=typer, ruta=ruta, positioner=[ruta], lagen=list(lagen), bara=bara, **extra)


OMRADEN = {
    "goteborg": {
        "namn": "Göteborg, spårvagnar",
        "layout": "layout",
        "typer": tidtabell.SPARVAGN,
        "ruta": None,
        "positioner": [(57.60, 11.80, 57.83, 11.97), (57.60, 11.97, 57.83, 12.12)],
        "lagen": ["tram"],
    },
    # Bussar och båtar i Göteborgs kommun, på en egen karta bredvid
    # spårvagnarna: alla ihop blir för trångt på en linjekarta. Tågen finns på
    # kartan "tag".
    "goteborg-buss": dict(omrade("Göteborg, buss och båt", "layout/goteborg-buss",
                                 (57.58, 11.72, 57.86, 12.15), BUSS_BAT, ("bus", "ferry"), bara=stadsbuss),
                          positioner=[(57.58, 11.72, 57.72, 11.95), (57.72, 11.72, 57.86, 11.95),
                                      (57.58, 11.95, 57.72, 12.15), (57.72, 11.95, 57.86, 12.15)]),
    # Expressbussarna går tvärs genom stan och ut i grannkommunerna, så de ritas
    # i sin helhet (ingen ruta). De är få bland alla bussar där, så positionerna
    # hämtas bara för kartans egna linjer: då räcker ett anrop.
    "goteborg-express": {
        "namn": "Göteborg, expressbussar",
        "layout": "layout/goteborg-express",
        "typer": tidtabell.BUSS,
        "ruta": None,
        "positioner": [(57.48, 11.65, 57.92, 12.40)],
        "lagen": ["bus"],
        "bara": expressbuss,
        "egna_linjer": True,
    },
    # Pendel- och regiontåg i hela Västra Götaland på en gemensam karta.
    "tag": dict(omrade("Tåg i Västra Götaland", "layout/tag",
                       (57.25, 11.20, 59.10, 14.30), tidtabell.TAG, ("train",), bara=None),
                positioner=[(57.25, 11.20, 58.10, 14.30), (58.10, 11.20, 59.10, 14.30)]),
    "kungsbacka": omrade("Kungsbacka", "layout/kungsbacka", (57.29, 11.85, 57.56, 12.42), bara=None),
    "molndal": omrade("Mölndal och Härryda", "layout/molndal", (57.56, 11.95, 57.68, 12.20)),
    "partille": omrade("Partille", "layout/partille", (57.71, 12.05, 57.78, 12.25), hemma=(57.71, 12.05, 57.78, 12.22)),
    "lerum": omrade("Lerum", "layout/lerum", (57.70, 12.15, 57.90, 12.55), hemma=(57.70, 12.22, 57.90, 12.55)),
    "kungalv": omrade("Kungälv", "layout/kungalv", (57.83, 11.70, 58.02, 12.15)),
    "alingsas": omrade("Alingsås", "layout/alingsas", (57.85, 12.35, 58.05, 12.75)),
    "boras": omrade("Borås", "layout/boras", (57.55, 12.65, 57.85, 13.25)),
    "trollhattan": omrade("Trollhättan och Vänersborg", "layout/trollhattan", (58.18, 12.05, 58.50, 12.55)),
    "uddevalla": omrade("Uddevalla", "layout/uddevalla", (58.22, 11.55, 58.50, 12.05)),
    "lidkoping": omrade("Lidköping", "layout/lidkoping", (58.35, 12.90, 58.65, 13.40)),
    "skovde": omrade("Skövde", "layout/skovde", (58.25, 13.65, 58.55, 14.15)),
}
