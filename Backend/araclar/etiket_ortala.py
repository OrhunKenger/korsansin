"""İlçe adlarının etiket noktasını sınırın tam ortasına taşır ve öncelik verir.

Nominatim'in verdiği nokta belediye binası gibi bir yer (çoğu zaman kıyıda, kenarda). Burada her ilçenin
en büyük parçasında kenarlara en uzak nokta bulunur (polylabel). Öncelik: önce öne çıkan ilçeler,
sonra alanı büyük olanlar. Harita uzaktayken çakışan adlardan önceliği düşük olan gizlenir.

Kullanım: python etiket_ortala.py <Harita/Veri klasörü>
"""

import heapq
import json
import math
import sys
from pathlib import Path

# Uzaktan bakınca adı ilk görünecek ilçeler (sırayla).
ONE_CIKAN = ["Kadıköy", "Beşiktaş", "Fatih", "Beyoğlu", "Üsküdar", "Şişli", "Bakırköy", "Sarıyer",
             "Ataşehir", "Beykoz", "Pendik", "Başakşehir", "Beylikdüzü", "Silivri", "Şile", "Çatalca",
             "Arnavutköy", "Tuzla", "Adalar"]


def halka_alani(h):
    return sum(h[i][0] * h[i + 1][1] - h[i + 1][0] * h[i][1] for i in range(len(h) - 1)) / 2


def nokta_kenar_uzakligi(x, y, halkalar):
    """Noktanın çokgen sınırına en kısa uzaklığı; içerideyse +, dışarıdaysa −."""
    ic = False
    en_az = math.inf
    for h in halkalar:
        for i in range(len(h) - 1):
            ax, ay = h[i]
            bx, by = h[i + 1]
            if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
                ic = not ic
            dx, dy = bx - ax, by - ay
            t = 0 if dx == dy == 0 else max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
            en_az = min(en_az, math.hypot(x - (ax + t * dx), y - (ay + t * dy)))
    return en_az if ic else -en_az


def polylabel(halkalar, hassasiyet=0.0002):
    """Mapbox polylabel: çokgenin içinde kenarlara en uzak nokta (boylam enlem ölçeği düzeltilmiş)."""
    k = math.cos(math.radians(sum(p[1] for p in halkalar[0]) / len(halkalar[0])))
    hl = [[(x * k, y) for x, y in h] for h in halkalar]
    xs = [p[0] for p in hl[0]]
    ys = [p[1] for p in hl[0]]
    minx, miny, maxx, maxy = min(xs), min(ys), max(xs), max(ys)
    boy = min(maxx - minx, maxy - miny)
    if boy == 0:
        return [halkalar[0][0][0], halkalar[0][0][1]]
    h = boy / 2
    kuyruk = []

    def hucre(x, y, h):
        d = nokta_kenar_uzakligi(x, y, hl)
        return (-(d + h * math.sqrt(2)), d, x, y, h)

    x = minx
    while x < maxx:
        y = miny
        while y < maxy:
            heapq.heappush(kuyruk, hucre(x + h, y + h, h))
            y += boy
        x += boy
    # Başlangıç: köşelerin ortalaması
    cx = sum(xs) / len(xs)
    cy = sum(ys) / len(ys)
    en_iyi = (None, nokta_kenar_uzakligi(cx, cy, hl), cx, cy, 0)
    while kuyruk:
        c = heapq.heappop(kuyruk)
        if c[1] > en_iyi[1]:
            en_iyi = c
        if -c[0] - en_iyi[1] <= hassasiyet:
            continue
        h2 = c[4] / 2
        for ox in (-h2, h2):
            for oy in (-h2, h2):
                heapq.heappush(kuyruk, hucre(c[2] + ox, c[3] + oy, h2))
    return [round(en_iyi[2] / k, 7), round(en_iyi[3], 7)]


def main():
    klasor = Path(sys.argv[1])
    dosya = klasor / "ilceler.geojson"
    veri = json.loads(dosya.read_text(encoding="utf-8"))
    for f in veri["features"]:
        g = f["geometry"]
        parcalar = [g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]
        en_buyuk = max(parcalar, key=lambda p: abs(halka_alani(p[0])))
        f["properties"]["etiket"] = polylabel(en_buyuk)
        f["properties"]["alan"] = round(sum(abs(halka_alani(p[0])) for p in parcalar), 6)
    dosya.write_text(json.dumps(veri, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    sirali = sorted(veri["features"], key=lambda f: -f["properties"]["alan"])
    oncelik = {ad: i for i, ad in enumerate(ONE_CIKAN)}
    for i, f in enumerate(sirali):
        ad = f["properties"]["ad"]
        oncelik.setdefault(ad, len(ONE_CIKAN) + i)
    adlar = [{"type": "Feature", "geometry": {"type": "Point", "coordinates": f["properties"]["etiket"]},
              "properties": {"ad": f["properties"]["ad"], "oncelik": oncelik[f["properties"]["ad"]]}}
             for f in veri["features"]]
    (klasor / "ilce_adlari.geojson").write_text(
        json.dumps({"type": "FeatureCollection", "features": adlar}, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8")
    for a in sorted(adlar, key=lambda a: a["properties"]["oncelik"]):
        print(a["properties"]["oncelik"], a["properties"]["ad"], a["geometry"]["coordinates"])


if __name__ == "__main__":
    main()
