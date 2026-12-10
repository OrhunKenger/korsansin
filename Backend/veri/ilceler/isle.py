"""İlçe profili için gerçek verileri ilçe bazında toplar (çıktı: profil_ham.json).

Kaynaklar (hepsi data.ibb.gov.tr):
- Nüfus Bilgileri (ham/nufus.xlsx): ilçe nüfusu, son yıl.
- Raylı Sistemler İstasyon Bazlı Yolcu (ham/rayli_istasyon_2025.csv): istasyonun ilçesi, günlük biniş.
- Taksi Durakları (ham/taksi_duraklari.geojson): konum -> ilçe.
- Saatlik Trafik Yoğunluk (ham/trafik_202411.csv + ../trafik_ham/*.csv): geohash -> ilçe, saat saat araç sayısı.
İlçe sınırları: iOS/Korsansin/Harita/Veri/ilceler.geojson (oyunun kendi sınırları).

Kullanım: py -3.11 -I veri/ilceler/isle.py   (Backend klasöründen)
"""

import csv
import datetime
import json
import sys
import unicodedata
from collections import defaultdict
from pathlib import Path

import openpyxl

BURASI = Path(__file__).resolve().parent
HAM = BURASI / "ham"
BACKEND = BURASI.parent.parent
sys.path.insert(0, str(BACKEND / "araclar"))
from avm_listesi import icinde  # noqa: E402

SINIR = json.loads((BACKEND.parent / "iOS/Korsansin/Harita/Veri/ilceler.geojson").read_text(encoding="utf-8"))["features"]
ILCELER = [f["properties"]["ad"] for f in SINIR]


def anahtar(ad: str) -> str:
    """Türkçe harf ve büyük/küçük farkını yok sayan karşılaştırma anahtarı."""
    ad = ad.replace("ı", "i").replace("İ", "i").replace("I", "i")
    ad = unicodedata.normalize("NFKD", ad).encode("ascii", "ignore").decode().lower()
    return ad.replace(" ", "")


AD = {anahtar(a): a for a in ILCELER}
_kutu = []
for f in SINIR:
    xs, ys = [], []

    def topla(k):
        if isinstance(k[0], (int, float)):
            xs.append(k[0]); ys.append(k[1])
        else:
            for x in k:
                topla(x)
    topla(f["geometry"]["coordinates"])
    _kutu.append((f["properties"]["ad"], min(xs), max(xs), min(ys), max(ys), f["geometry"]))


def ilce_bul(boylam: float, enlem: float):
    for ad, x0, x1, y0, y1, g in _kutu:
        if x0 <= boylam <= x1 and y0 <= enlem <= y1 and icinde((boylam, enlem), g):
            return ad
    return None


sonuc = {a: {} for a in ILCELER}

# 1) Nüfus (son yıl)
wb = openpyxl.load_workbook(HAM / "nufus.xlsx", read_only=True)
satirlar = list(wb.worksheets[0].iter_rows(values_only=True))
son_yil = max(r[0] for r in satirlar[1:] if isinstance(r[0], int))
for r in satirlar[1:]:
    if r[0] == son_yil and r[1] and anahtar(r[1]) in AD:
        sonuc[AD[anahtar(r[1])]]["nufus"] = sum(x for x in r[3:] if isinstance(x, int))
print("nüfus yılı:", son_yil)

# 2) Raylı sistem istasyon binişleri (2025): günlük ortalama, hafta içi / hafta sonu
rayli = defaultdict(lambda: {"hi": 0, "hs": 0})
gunler = {"hi": set(), "hs": set()}
with (HAM / "rayli_istasyon_2025.csv").open(encoding="utf-8-sig", newline="") as f:
    for r in csv.DictReader(f, delimiter=";"):
        a = AD.get(anahtar(r["town"] or ""))
        if not a:
            continue
        t = datetime.date(int(r["transaction_year"]), int(r["transaction_month"]), int(r["transaction_day"]))
        tur = "hs" if t.weekday() >= 5 else "hi"
        rayli[a][tur] += int(r["passage_cnt"] or 0)
        gunler[tur].add(t)
for a, v in rayli.items():
    sonuc[a]["rayli_hafta_ici_gunluk"] = round(v["hi"] / max(1, len(gunler["hi"])))
    sonuc[a]["rayli_hafta_sonu_gunluk"] = round(v["hs"] / max(1, len(gunler["hs"])))
print("raylı gün sayısı:", len(gunler["hi"]), "hafta içi,", len(gunler["hs"]), "hafta sonu")

# 3) Taksi durakları
durak = defaultdict(int)
for o in json.loads((HAM / "taksi_duraklari.geojson").read_text(encoding="utf-8"))["features"]:
    a = ilce_bul(*o["geometry"]["coordinates"][:2])
    if a:
        durak[a] += 1
for a in ILCELER:
    sonuc[a]["taksi_duragi"] = durak.get(a, 0)

# 4) Trafik: saat saat araç sayısı (hafta içi / hafta sonu), 3 ay
gh_ilce = {}
arac = defaultdict(lambda: {"hi": [0] * 24, "hs": [0] * 24})
tgun = {"hi": set(), "hs": set()}
dosyalar = [HAM / "trafik_202411.csv", *sorted((BACKEND / "veri/trafik_ham").glob("traffic_density_*.csv"))]
for d in dosyalar:
    with d.open(encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            gh = r["GEOHASH"]
            if gh not in gh_ilce:
                gh_ilce[gh] = ilce_bul(float(r["LONGITUDE"]), float(r["LATITUDE"]))
            a = gh_ilce[gh]
            if not a:
                continue
            an = datetime.datetime.fromisoformat(r["DATE_TIME"])
            tur = "hs" if an.weekday() >= 5 else "hi"
            arac[a][tur][an.hour] += int(r["NUMBER_OF_VEHICLES"] or 0)
            tgun[tur].add(an.date())
print("trafik dosyaları:", [p.name for p in dosyalar], "gün:", len(tgun["hi"]), "+", len(tgun["hs"]))
for a, v in arac.items():
    for tur in ("hi", "hs"):
        top = sum(v[tur])
        sonuc[a][f"trafik_{tur}_saat"] = [round(x / top, 4) if top else 0 for x in v[tur]]
        sonuc[a][f"trafik_{tur}_gunluk"] = round(top / max(1, len(tgun[tur])))

(BURASI / "profil_ham.json").write_text(json.dumps(sonuc, ensure_ascii=False, indent=1), encoding="utf-8")
sys.stdout.reconfigure(encoding="utf-8")
for a in sorted(ILCELER, key=lambda x: -sonuc[x].get("nufus", 0)):
    v = sonuc[a]
    hi = v.get("trafik_hi_saat") or [0] * 24
    tepe = sorted(range(24), key=lambda h: -hi[h])[:2]
    hs = v.get("trafik_hs_saat") or [0] * 24
    gece = sum(hs[h] for h in (0, 1, 2, 3, 4))
    print(f"{a:14} nüfus {v.get('nufus', 0):>8}  raylı {v.get('rayli_hafta_ici_gunluk', 0):>7}"
          f"  durak {v['taksi_duragi']:>3}  trafik tepe {tepe}  hs gece %{gece*100:.1f}")
