"""Kör från valfri katalog efter att linjekartorna i layout/ har byggts om."""
import json
from pathlib import Path

ios = Path(__file__).resolve().parent
layout = ios.parent / "layout"
index = {}
for path in sorted(layout.rglob("layout.json")):
    if not (path.parent / "karta.svg").exists():
        continue
    key = "goteborg" if path.parent == layout else path.parent.name
    data = json.loads(path.read_text(encoding="utf-8"))
    index[key] = {
        "stopp": sorted({n for n, _, _ in data["stationer"] if "Vändslinga" not in n}),
        "linjer": sorted({line["namn"] for line in data["linjer"]}),
    }

(ios / "Trafiken" / "Sokindex.json").write_text(
    json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
)
