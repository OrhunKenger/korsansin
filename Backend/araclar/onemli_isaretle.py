"""İstanbul seviyesinde her zaman görünecek simge yerleri işaretler (yerler.geojson'a "onemli": true).

Liste: veri/onemli_yerler.txt. Listede olup veride bulunamayan ad ekrana yazılır.
Kullanım: python -I araclar/onemli_isaretle.py <Veri klasörü>
"""

import json
import sys
from pathlib import Path

LISTE = Path(__file__).parent.parent / "veri" / "onemli_yerler.txt"


def isaretle(veri: Path) -> None:
    adlar = {s.strip() for s in LISTE.read_text(encoding="utf-8").splitlines()
             if s.strip() and not s.startswith("#")}
    yerler = json.loads((veri / "yerler.geojson").read_text(encoding="utf-8"))
    bulunan = set()
    for o in yerler["features"]:
        p = o["properties"]
        p["onemli"] = p.get("ad") in adlar
        if p["onemli"]:
            bulunan.add(p["ad"])
    (veri / "yerler.geojson").write_text(json.dumps(yerler, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"önemli: {len(bulunan)}/{len(adlar)}; bulunamayan: {sorted(adlar - bulunan)}")


if __name__ == "__main__":
    isaretle(Path(sys.argv[1]))
