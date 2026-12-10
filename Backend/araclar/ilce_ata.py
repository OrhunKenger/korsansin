"""Her yere bulunduğu İstanbul ilçesini yazar (yerler.geojson'a "ilce" alanı).

Haritada yerler sadece seçili ilçede görünür; bunun için her yerin ilçesi bilinmeli.
İlçe, ilceler.geojson sınırlarının içinde kalmaya göre bulunur; hiçbirine düşmeyen
(kıyıdaki birkaç metrelik kayma) en yakın ilçe merkezine atanır.

Kullanım: python -I araclar/ilce_ata.py <Veri klasörü>
"""

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from avm_listesi import icinde  # noqa: E402


def ata(veri: Path) -> None:
    yerler = json.loads((veri / "yerler.geojson").read_text(encoding="utf-8"))
    ilceler = json.loads((veri / "ilceler.geojson").read_text(encoding="utf-8"))["features"]
    disarida = 0
    for o in yerler["features"]:
        n = tuple(o["geometry"]["coordinates"])
        ad = next((i["properties"]["ad"] for i in ilceler if icinde(n, i["geometry"])), None)
        if ad is None:
            disarida += 1
            ad = min(ilceler, key=lambda i: math.dist(n, i["properties"]["etiket"]))["properties"]["ad"]
        o["properties"]["ilce"] = ad
    (veri / "yerler.geojson").write_text(json.dumps(yerler, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{len(yerler['features'])} yere ilçe yazıldı ({disarida} tanesi sınır dışı, en yakına)")


if __name__ == "__main__":
    ata(Path(sys.argv[1]))
