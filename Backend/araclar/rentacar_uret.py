"""Haritadaki rent a car firmalarını ve şubelerini üretir (kendi uydurduğumuz firmalar).

Orhun'un kararı (10.12): her ilçede 3-4 şube, gelişmiş ilçelerde 5-6. 8 büyük firma
(en büyüğü 9, en küçüğü 2 şube; çoğu 4-5), geri kalanı tek şubeli küçük firmalar.
Büyükler yeni ve çeşitli araba, pahalı, korsanlığa göz yummaz; küçükler ucuz ve eski
arabalı, bir kısmı korsanlığı bilerek kiralar. Adalar'da araba yasak: şube yok.

Konum: ilçedeki bir yerin (karakol, AVM, hastane...) ya da ilçe merkezinin 150-900 m
yakınında rastgele bir nokta; ilçe sınırının içinde kalmalı, OSRM "nearest" ile en
yakın yola oturtulur. Aynı ilçede iki şube arası en az 700 m.

Sabit tohum: aynı girdiyle hep aynı sonuç. Çıktılar:
  - Backend/veri/rentacar.json (tek kaynak: firmalar + şubeler)
  - yerler.geojson'a tur "rentacar" olarak eklenir (öncekiler silinip yeniden)

Kullanım: python -I araclar/rentacar_uret.py <Veri klasörü>
"""

import json
import math
import random
import sys
import time
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from avm_listesi import icinde  # noqa: E402

BURASI = Path(__file__).parent.parent
CIKTI = BURASI / "veri" / "rentacar.json"
OSRM = "https://router.project-osrm.org/nearest/v1/driving/{},{}?number=1"
UA = {"User-Agent": "routing-dev-client"}
TOHUM = 20261210

GELISMIS = {"Kadıköy", "Beşiktaş", "Şişli", "Üsküdar", "Ataşehir", "Bakırköy", "Beylikdüzü", "Esenyurt",
            "Ümraniye", "Kartal", "Maltepe", "Sarıyer", "Başakşehir", "Pendik"}
SUBESIZ = {"Adalar"}

# (ad, şube sayısı, renk)
BUYUKLER = [
    ("Boğaz Kiralama", 9, "#1F5FBF"),
    ("Pusula Rent a Car", 7, "#E4572E"),
    ("Çınar Filo", 6, "#2E8B57"),
    ("Lale Oto Kiralama", 5, "#C2185B"),
    ("Mavi Yol", 5, "#0097A7"),
    ("Köprü Kiralama", 4, "#6A4C93"),
    ("Galata Filo", 3, "#B8860B"),
    ("Yıldız Rent a Car", 2, "#37474F"),
]
# Büyüklerden kazançtan pay da sunanlar (diğerleri sadece günlük kira).
PAY_SUNAN_BUYUKLER = {"Galata Filo", "Yıldız Rent a Car"}

SOYADLAR = ["Yılmaz", "Kaya", "Demir", "Şahin", "Çelik", "Yıldırım", "Öztürk", "Aydın", "Özdemir", "Arslan",
            "Doğan", "Kılıç", "Aslan", "Çetin", "Kara", "Koç", "Kurt", "Özkan", "Şimşek", "Polat", "Korkmaz",
            "Erdem", "Güneş", "Aksoy", "Tekin", "Bulut", "Avcı", "Uçar", "Tunç", "Karaca", "Kaplan", "Bozkurt",
            "Akın", "Ateş", "Coşkun", "Keskin", "Sezer", "Turan", "Duman", "Yavuz", "Bayram", "Ekinci",
            "Kocabaş", "Uysal", "Taş", "Altun", "Gündoğdu", "Erkan", "Sarı", "Özer"]
ADLAR = ["Ercan", "Hakan", "Murat", "Serkan", "Cengiz", "Levent", "Kemal", "Sinan", "Tuncay", "Ferhat",
         "Erkan", "Gökhan", "Okan", "Cem", "Selim", "Orhan", "Nihat", "Rıza", "Yavuz", "Halil"]
KELIMELER = ["Güven", "Yeni Yol", "Anahtar", "Teker", "Rota", "Kervan", "Doruk", "Kardelen", "Umut", "Dostlar",
             "Tez", "Huzur", "Bereket", "Ekspres", "Kuzey", "Martıkuşu", "Şimşek", "Ova", "Liman", "Eksen"]
EKLER = ["Oto Kiralama", "Rent a Car", "Araç Kiralama", "Oto"]
KUCUK_RENKLER = ["#455A64", "#8D6E63", "#5D4037", "#1565C0", "#2E7D32", "#AD1457", "#EF6C00", "#00838F",
                 "#6D4C41", "#283593", "#9E9D24", "#D84315", "#4E342E", "#00695C", "#7B1FA2"]


def metre(a: tuple[float, float], b: tuple[float, float]) -> float:
    """[boylam, enlem] iki nokta arası yaklaşık metre."""
    dx = (a[0] - b[0]) * 111_320 * math.cos(math.radians((a[1] + b[1]) / 2))
    dy = (a[1] - b[1]) * 110_540
    return math.hypot(dx, dy)


def yola_oturt(nokta: tuple[float, float]) -> tuple[float, float] | None:
    istek = urllib.request.Request(OSRM.format(nokta[0], nokta[1]), headers=UA)
    for deneme in range(3):
        try:
            with urllib.request.urlopen(istek, timeout=15) as y:
                veri = json.load(y)
            if veri.get("code") == "Ok" and veri["waypoints"]:
                w = veri["waypoints"][0]
                if w["distance"] > 250:  # yol çok uzaksa (orman, su) bu noktayı kullanma
                    return None
                return (round(w["location"][0], 6), round(w["location"][1], 6))
            return None
        except Exception:
            time.sleep(2 + deneme * 2)
    return None


def kucuk_adi(r: random.Random, ilce: str, kullanilan: set[str]) -> str:
    while True:
        secim = r.random()
        if secim < 0.4:
            ad = f"{r.choice(SOYADLAR)} {r.choice(EKLER)}"
        elif secim < 0.6:
            ad = f"{r.choice(ADLAR)} {r.choice(EKLER)}"
        elif secim < 0.8:
            ad = f"{r.choice(KELIMELER)} {r.choice(EKLER)}"
        else:
            ad = f"{ilce} {r.choice(EKLER)}"
        if ad not in kullanilan:
            kullanilan.add(ad)
            return ad


def uret(veri: Path) -> None:
    r = random.Random(TOHUM)
    ilceler = json.loads((veri / "ilceler.geojson").read_text(encoding="utf-8"))["features"]
    yerler = json.loads((veri / "yerler.geojson").read_text(encoding="utf-8"))
    yerler["features"] = [o for o in yerler["features"] if o["properties"]["tur"] != "rentacar"]

    # İlçe başına şube sayısı.
    sayilar = {}
    for i in sorted(ilceler, key=lambda i: i["properties"]["ad"]):
        ad = i["properties"]["ad"]
        if ad in SUBESIZ:
            continue
        sayilar[ad] = r.choice([5, 6]) if ad in GELISMIS else r.choice([3, 4])

    # Büyük firmaların şubeleri: her firma bir ilçede en fazla bir şube; önce gelişmiş ilçeler.
    yuvalar = {ad: [] for ad in sayilar}  # ilçe -> firma adı listesi (None = küçük firma)
    for ad, sube_sayisi, _ in BUYUKLER:
        adaylar = sorted(sayilar, key=lambda i: (i not in GELISMIS, len(yuvalar[i]) / sayilar[i], r.random()))
        secilen = [i for i in adaylar if len(yuvalar[i]) < sayilar[i] - 1][:sube_sayisi]
        for i in secilen:
            yuvalar[i].append(ad)
    for i in yuvalar:
        yuvalar[i] += [None] * (sayilar[i] - len(yuvalar[i]))

    firmalar = []
    for ad, _, renk in BUYUKLER:
        firmalar.append({
            "id": len(firmalar) + 1, "ad": ad, "buyuk": True, "renk": renk,
            "fiyat_carpani": round(r.uniform(1.10, 1.30), 2),
            "korsana_goz_yumar": False,
            "pay_orani": round(r.uniform(0.30, 0.35), 2),
            "turler": ["sabit", "pay"] if ad in PAY_SUNAN_BUYUKLER else ["sabit"],
            "yas_araligi": [0, 4], "filo_araligi": [8, 14],
        })
    firma_id = {f["ad"]: f["id"] for f in firmalar}
    kullanilan = {f["ad"] for f in firmalar}

    subeler = []
    for ilce in sorted(yuvalar):
        geo = next(i for i in ilceler if i["properties"]["ad"] == ilce)
        capalar = [tuple(o["geometry"]["coordinates"]) for o in yerler["features"]
                   if o["properties"]["ilce"] == ilce] + [tuple(geo["properties"]["etiket"])]
        konumlar: list[tuple[float, float]] = []
        for firma in yuvalar[ilce]:
            konum = None
            for _ in range(60):
                c = r.choice(capalar)
                aci, uzak = r.uniform(0, 2 * math.pi), r.uniform(150, 900)
                aday = (c[0] + uzak * math.cos(aci) / (111_320 * math.cos(math.radians(c[1]))),
                        c[1] + uzak * math.sin(aci) / 110_540)
                if not icinde(aday, geo["geometry"]):
                    continue
                if any(metre(aday, k) < 700 for k in konumlar):
                    continue
                yol = yola_oturt(aday)
                time.sleep(1.1)  # açık sunucuya saniyede en fazla bir istek
                if yol and icinde(yol, geo["geometry"]) and all(metre(yol, k) >= 700 for k in konumlar):
                    konum = yol
                    break
            if konum is None:
                print(f"UYARI: {ilce} için yer bulunamadı ({firma or 'küçük firma'})")
                continue
            konumlar.append(konum)

            if firma is None:
                korsan = r.random() < 0.4
                turler = r.choice([["sabit"], ["sabit", "pay"], ["pay"]]) if korsan else \
                    r.choice([["sabit"], ["sabit"], ["sabit", "pay"]])
                firmalar.append({
                    "id": len(firmalar) + 1, "ad": kucuk_adi(r, ilce, kullanilan), "buyuk": False,
                    "renk": r.choice(KUCUK_RENKLER),
                    "fiyat_carpani": round(r.uniform(0.75, 0.95), 2),
                    "korsana_goz_yumar": korsan,
                    "pay_orani": round(r.uniform(0.25, 0.30), 2),
                    "turler": turler,
                    "yas_araligi": [5, 15], "filo_araligi": [3, 6],
                })
                fid = firmalar[-1]["id"]
            else:
                fid = firma_id[firma]
            subeler.append({"id": len(subeler) + 1, "firma_id": fid, "ilce": ilce,
                            "enlem": konum[1], "boylam": konum[0]})
        print(f"{ilce}: {len(konumlar)}/{len(yuvalar[ilce])}")

    CIKTI.write_text(json.dumps({"firmalar": firmalar, "subeler": subeler}, ensure_ascii=False, indent=1),
                     encoding="utf-8")
    ad_of = {f["id"]: f["ad"] for f in firmalar}
    for s in subeler:
        yerler["features"].append({
            "type": "Feature",
            "geometry": {"type": "Point", "coordinates": [s["boylam"], s["enlem"]]},
            "properties": {"ad": ad_of[s["firma_id"]], "tur": "rentacar", "ilce": s["ilce"], "onemli": False,
                           "sube_id": s["id"]},
        })
    (veri / "yerler.geojson").write_text(json.dumps(yerler, ensure_ascii=False, separators=(",", ":")),
                                         encoding="utf-8")
    buyuk = sum(1 for s in subeler if s["firma_id"] <= len(BUYUKLER))
    print(f"{len(firmalar)} firma, {len(subeler)} şube ({buyuk} büyük firma şubesi)")


if __name__ == "__main__":
    uret(Path(sys.argv[1]))
