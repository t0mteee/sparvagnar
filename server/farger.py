"""Linjernas färger: paletten kartorna ritas med, och färger åt linjer som inte är ritade.

En linje kan sakna plats på kartan, som en regionbuss som bara passerar eller
en linje som är ny sedan kartan ritades. Den får ändå en egen färg, och samma
varje dag.
"""
import zlib
from collections import Counter

PALETT = ["#e6194b", "#3cb44b", "#4363d8", "#f58231", "#911eb4", "#f032e6", "#42d4f4", "#9a6324",
          "#469990", "#ffe119", "#800000", "#bfef45", "#808000", "#e6a100"]
TAG = {"Tåg": "#1f3a93", "Öresund": "#c2185b"}
GRA = "#8a97a6"         # så märker bygg_layout.py en linje som inte är ritad


def text(bg):
    """Textfärgen som syns bäst på en linjeskylt."""
    r, g, b = (int(bg[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return "#0b1016" if 0.299 * r + 0.587 * g + 0.114 * b > 0.6 else "#ffffff"


def for_linjer(namn, layout, fasta=None):
    """(färg, textfärg) för varje linje i namn.

    Kartans egna färger gäller först, sedan fasta (linje -> färg), och annars en
    av de färger kartan använder minst, utpekad av linjens namn.
    """
    ritade = {l["namn"]: (l["farg"], l["text"]) for l in layout["linjer"] if l["farg"].lower() != GRA}
    antal = Counter(f.lower() for f, _ in ritade.values())
    minst = min(antal[f] for f in PALETT)
    lediga = [f for f in PALETT if antal[f] == minst]
    fasta = TAG | (fasta or {})
    ut = {}
    for l in namn:
        f = fasta.get(l) or lediga[zlib.crc32(l.encode()) % len(lediga)]
        ut[l] = ritade.get(l) or (f, text(f))
    return ut
