"""Çevirme noktası havuzu: polisin yol kontrolü kurabileceği, yola oturtulmuş noktalar.

Oyun her oyuncunun her günü için bu havuzdan tohumla seçer (supabase/functions/oyun/cevirme.ts).
Türler:
  kopru     köprü ve tünel bağlantıları (elle yazıldı)
  gise      otoyol gişeleri (elle yazıldı)
  anayol    büyük ana yol noktaları (elle yazıldı + sikisik_noktalar.json, İBB trafik verisi)
  havalimani havalimanı giriş-çıkışları (ozel_noktalar.json)
  sokak     şehir içi yollar (trafik_tablosu.csv kareleri; ilçenin çevirme puanına göre seçilir)

Her nokta OSRM "nearest" ile en yakın yola oturtulur, yolun adı oradan alınır. Yola 300 m'den
uzak kalan nokta atılır. İlçe, ilceler.geojson sınırlarından bulunur.

Kullanım: python -I araclar/cevirme_noktalari.py   (çıktı: veri/cevirme_noktalari.json)
"""

import csv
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
VERI = BURASI / "veri"
HARITA = BURASI.parent / "iOS" / "Korsansin" / "Harita" / "Veri"
OSRM = "https://router.project-osrm.org"
SOKAK_SAYISI = 420
EN_YAKIN_IKI_NOKTA_M = 700  # aynı türden iki nokta birbirine bundan yakın olmaz

# (ad, enlem, boylam, tür). Konumlar yaklaşık; OSRM en yakın yola oturtur, yol adı kontrol için basılır.
ELLE = [
    ("15 Temmuz Şehitler Köprüsü, Avrupa girişi", 41.0478, 29.0262, "kopru"),
    ("15 Temmuz Şehitler Köprüsü, Anadolu çıkışı", 41.0436, 29.0447, "kopru"),
    ("Fatih Sultan Mehmet Köprüsü, Hisarüstü bağlantısı", 41.0905, 29.0488, "kopru"),
    ("Fatih Sultan Mehmet Köprüsü, Kavacık bağlantısı", 41.0921, 29.0731, "kopru"),
    ("Yavuz Sultan Selim Köprüsü bağlantısı", 41.2030, 29.1090, "kopru"),
    ("Avrasya Tüneli, Kazlıçeşme girişi", 40.9955, 28.9300, "kopru"),
    ("Avrasya Tüneli, Göztepe çıkışı", 40.9925, 29.0350, "kopru"),
    ("Haliç Köprüsü", 41.0395, 28.9450, "kopru"),
    ("Galata Köprüsü", 41.0202, 28.9735, "kopru"),
    ("Çamlıca Gişeleri", 41.0290, 29.0980, "gise"),
    ("Mahmutbey Gişeleri", 41.0555, 28.8165, "gise"),
    ("Hasdal Gişeleri", 41.0875, 28.9560, "gise"),
    ("Kurtköy Gişeleri", 40.9180, 29.3030, "gise"),
    ("D-100 Kozyatağı", 40.9765, 29.0975, "anayol"),
    ("D-100 Bostancı", 40.9655, 29.1010, "anayol"),
    ("D-100 Kartal", 40.8985, 29.1880, "anayol"),
    ("D-100 Mecidiyeköy", 41.0668, 28.9955, "anayol"),
    ("D-100 Zincirlikuyu", 41.0705, 29.0118, "anayol"),
    ("D-100 Cevizlibağ", 41.0165, 28.9180, "anayol"),
    ("D-100 Haramidere", 40.9955, 28.6810, "anayol"),
    ("TEM Seyrantepe", 41.0995, 28.9955, "anayol"),
    ("TEM Mall of İstanbul önü", 41.0635, 28.8070, "anayol"),
    ("TEM Ümraniye", 41.0250, 29.1160, "anayol"),
    ("Altunizade", 41.0225, 29.0450, "anayol"),
    ("Levent", 41.0815, 29.0110, "anayol"),
]


def nearest(enlem: float, boylam: float) -> tuple[float, float, str, float] | None:
    adres = f"{OSRM}/nearest/v1/driving/{boylam},{enlem}?number=1"
    for deneme in range(4):
        try:
            istek = urllib.request.Request(adres, headers={"User-Agent": "routing-dev-client"})
            with urllib.request.urlopen(istek, timeout=20) as y:
                veri = json.load(y)
            if veri.get("code") != "Ok" or not veri.get("waypoints"):
                return None
            w = veri["waypoints"][0]
            b, e = w["location"]
            return e, b, w.get("name") or "", float(w.get("distance", 0))
        except Exception as hata:  # ağ hatası: bekle, yeniden dene
            print(f"  yeniden deneniyor ({hata})", flush=True)
            time.sleep(3 + deneme * 3)
    return None


def metre(e1: float, b1: float, e2: float, b2: float) -> float:
    r = math.pi / 180
    x = (b2 - b1) * r * math.cos((e1 + e2) / 2 * r)
    y = (e2 - e1) * r
    return 6_371_000 * math.hypot(x, y)


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    rnd = random.Random(20261213)
    ilceler = json.loads((HARITA / "ilceler.geojson").read_text(encoding="utf-8"))["features"]

    def ilce_bul(enlem: float, boylam: float) -> str | None:
        n = (boylam, enlem)
        return next((i["properties"]["ad"] for i in ilceler if icinde(n, i["geometry"])), None)

    puan: dict[str, int] = {}
    with open(VERI / "ilceler" / "ilce_profili.csv", encoding="utf-8") as f:
        for s in csv.DictReader(f):
            puan[s["ilce"]] = int(s["cevirme_onerisi"])

    adaylar: list[tuple[str, float, float, str]] = list(ELLE)
    for s in json.loads((VERI / "ilceler" / "sikisik_noktalar.json").read_text(encoding="utf-8")):
        adaylar.append((s["ad"], s["enlem"], s["boylam"], "anayol"))
    for s in json.loads((VERI / "ilceler" / "ozel_noktalar.json").read_text(encoding="utf-8")):
        adaylar.append((s["ad"], s["enlem"], s["boylam"], "havalimani"))

    # Sokak havuzu: şehir içi hızdaki trafik kareleri (otoyollar anayol türünde zaten var).
    kareler: dict[str, tuple[float, float, float]] = {}
    with open(VERI / "trafik_tablosu.csv", encoding="utf-8") as f:
        for s in csv.DictReader(f):
            if s["geohash"] not in kareler:
                kareler[s["geohash"]] = (float(s["enlem"]), float(s["boylam"]), float(s["serbest_hiz"]))
    sehir = [(e, b) for e, b, h in kareler.values() if 15 <= h <= 75]
    agirlikli = []
    for e, b in sehir:
        ilce = ilce_bul(e, b)
        if ilce and ilce != "Adalar":
            agirlikli.append((e, b, ilce, puan.get(ilce, 2) ** 2))
    rnd.shuffle(agirlikli)
    secilen: list[tuple[float, float, str]] = []
    toplam = sum(a[3] for a in agirlikli)
    while len(secilen) < SOKAK_SAYISI * 1.4 and agirlikli:
        x = rnd.random() * toplam
        for i, a in enumerate(agirlikli):
            x -= a[3]
            if x <= 0:
                secilen.append((a[0], a[1], a[2]))
                toplam -= a[3]
                agirlikli.pop(i)
                break
    for e, b, _ in secilen:
        adaylar.append(("", e, b, "sokak"))

    sonuc: list[dict] = []
    sokak = 0
    for i, (ad, e, b, tur) in enumerate(adaylar):
        if tur == "sokak" and sokak >= SOKAK_SAYISI:
            continue
        n = nearest(e, b)
        time.sleep(0.35)
        if not n:
            print(f"{i}: yol bulunamadı {ad or (e, b)}", flush=True)
            continue
        ye, yb, yol, uzak = n
        if uzak > (500 if tur == "havalimani" else 300):
            print(f"{i}: yola uzak ({uzak:.0f} m) {ad or (e, b)}", flush=True)
            continue
        if any(s["tur"] == tur and metre(ye, yb, s["enlem"], s["boylam"]) < EN_YAKIN_IKI_NOKTA_M for s in sonuc):
            continue
        ilce = ilce_bul(ye, yb) or ilce_bul(e, b)
        if not ilce:
            continue
        if not ad:
            ad = f"{yol}, {ilce}" if yol else f"{ilce}, ara sokak"
        # Elle yazılan köprü/gişe/ana yol noktası zaten yolun üstünde: nearest yan sokağa kaydırabiliyor.
        if tur in ("kopru", "gise") or (tur == "anayol" and any(ad == x[0] for x in ELLE)):
            ye, yb = e, b
        if tur != "sokak":
            print(f"{tur:10} {ad}  → yol: {yol or '-'} ({uzak:.0f} m)", flush=True)
        else:
            sokak += 1
            if sokak % 50 == 0:
                print(f"sokak {sokak}", flush=True)
        sonuc.append({"tur": tur, "ad": ad, "ilce": ilce, "enlem": round(ye, 6), "boylam": round(yb, 6)})

    (VERI / "cevirme_noktalari.json").write_text(json.dumps(sonuc, ensure_ascii=False, indent=1), encoding="utf-8")
    from collections import Counter
    print("BİTTİ", len(sonuc), Counter(s["tur"] for s in sonuc))


if __name__ == "__main__":
    main()
