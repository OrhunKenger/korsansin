"""İlçe profil tablosu: profil_ham.json + sege_2022.csv + sikisik_noktalar.json -> ilce_profili.csv

Puanlar 1-5, 39 ilçe arasındaki sıraya göre (en düşük %20 = 1, en yüksek %20 = 5).
- yolcu: nüfus + raylı sistem binişi + taksi durağı sayısı (üçünün sıra toplamı)
- gece: hafta sonu 00-05 trafik payı
- gelir: SEGE-2022 skoru
- trafik: hafta içi yoğun saatlerde (07-09, 17-20) ortalama akış (hız / serbest hız); düşük akış = sıkışık
- cevirme (öneri): trafik + sıkışık ana yol noktası sayısı + haberde korsan denetimi geçen ilçe
Yoğun dilim: ilçenin hafta içi saat profilinde şehir ortalamasına göre en baskın dilim.
"""

import csv
import json
import sys
from pathlib import Path

BURASI = Path(__file__).resolve().parent
ham = json.loads((BURASI / "profil_ham.json").read_text(encoding="utf-8"))
sege = {r["ilce"]: float(r["sege_skoru"]) for r in csv.DictReader((BURASI / "sege_2022.csv").open(encoding="utf-8"))}
sikisik = json.loads((BURASI / "sikisik_noktalar.json").read_text(encoding="utf-8"))
akis = json.loads((BURASI / "yogun_saat_akis.json").read_text(encoding="utf-8"))
# Raylı biniş: istasyon koordinatından bulunan ilçe (veri setindeki "town" alanı hatalı, ör. Gayrettepe -> Şişli)
rayli = json.loads((BURASI / "rayli_konumdan_2024.json").read_text(encoding="utf-8"))
HABER = {"Esenyurt", "Bağcılar", "Avcılar", "Kadıköy", "Beyoğlu", "Arnavutköy"}  # 10.12 araştırması

ilceler = sorted(ham)
for a in ilceler:
    v = ham[a]
    v["sege"] = sege.get(a)
    v["sikisik"] = sum(1 for s in sikisik if s["ad"].endswith(a))
    hs = v.get("trafik_hs_saat") or [0] * 24
    v["gece_payi"] = sum(hs[h] for h in range(5))


def puan(anahtar_fn):
    sira = sorted(ilceler, key=anahtar_fn)
    return {a: 1 + min(4, i * 5 // len(sira)) for i, a in enumerate(sira)}


p_nufus = puan(lambda a: ham[a].get("nufus", 0))
p_rayli = puan(lambda a: rayli.get(a, 0))
p_durak = puan(lambda a: ham[a].get("taksi_duragi", 0))
p_yolcu = puan(lambda a: p_nufus[a] + p_rayli[a] + p_durak[a] + ham[a].get("nufus", 0) / 1e9)
# Orhun'un düzeltmeleri (10.12): veri gündüz nüfusunu ve metrobüsü göremiyor.
YOLCU_DUZELTME = {"Beşiktaş": 5, "Beyoğlu": 5, "Esenyurt": 4, "Avcılar": 3, "Esenler": 3, "Arnavutköy": 2}
ham_yolcu = dict(p_yolcu)
p_yolcu.update(YOLCU_DUZELTME)
p_gece = puan(lambda a: ham[a]["gece_payi"])
# Gece payı yüksek ama gece hayatı değil, gece geçen kamyon/otoyol trafiği (Orhun onayı, 10.12).
p_gece.update({"Sultanbeyli": 1, "Beykoz": 2})
p_gelir = puan(lambda a: ham[a]["sege"] or 0)
p_trafik = puan(lambda a: -akis.get(a, 1.0))
p_cevirme = puan(lambda a: p_trafik[a] + min(2, ham[a]["sikisik"]) + (1 if a in HABER else 0) - akis.get(a, 1.0) / 1e3)

# Şehir ortalaması saat profili (hafta içi)
ort = [0.0] * 24
for a in ilceler:
    for h, x in enumerate(ham[a].get("trafik_hi_saat") or [0] * 24):
        ort[h] += x / len(ilceler)
DILIM = {"sabah": range(7, 10), "öğle": range(13, 17), "akşam": range(17, 23)}


def yogun_dilim(a):
    s = ham[a].get("trafik_hi_saat")
    if not s:
        return "-"
    fark = {d: sum(s[h] - ort[h] for h in r) / len(r) for d, r in DILIM.items()}
    return max(fark, key=fark.get)


satirlar = []
for a in sorted(ilceler, key=lambda x: (-p_yolcu[x], x)):
    v = ham[a]
    satirlar.append({
        "ilce": a, "nufus": v.get("nufus", 0), "rayli_gunluk": rayli.get(a, 0),
        "yolcu": p_yolcu[a], "yolcu_veriden": ham_yolcu[a], "yogun_dilim": yogun_dilim(a), "gece": p_gece[a], "gece_payi_yuzde": round(v["gece_payi"] * 100, 1),
        "gelir": p_gelir[a], "sege": v["sege"], "trafik": p_trafik[a], "yogun_saat_akis": akis.get(a), "sikisik_nokta": v["sikisik"],
        "haberde_denetim": a in HABER, "cevirme_onerisi": p_cevirme[a],
    })
with (BURASI / "ilce_profili.csv").open("w", encoding="utf-8", newline="") as f:
    w = csv.DictWriter(f, fieldnames=list(satirlar[0]))
    w.writeheader()
    w.writerows(satirlar)
sys.stdout.reconfigure(encoding="utf-8")
print("| İlçe | Yolcu | Yoğun dilim | Gece | Gelir | Trafik | Çevirme (öneri) |")
print("|---|---|---|---|---|---|---|")
for r in satirlar:
    print(f"| {r['ilce']} | {r['yolcu']} | {r['yogun_dilim']} | {r['gece']} | {r['gelir']} | {r['trafik']} | {r['cevirme_onerisi']} |")

# İlçeden ayrı özel çevirme noktaları (ilçe puanını değil, o noktayı etkiler). Orhun, 10.12.
OZEL = [
    {"ad": "İstanbul Havalimanı", "ilce": "Arnavutköy", "enlem": 41.2620, "boylam": 28.7420, "cevirme": 5,
     "neden": "korsan taksinin en çok çalıştığı yer; giriş-çıkış yolları sabit çevirme noktası"},
    {"ad": "Sabiha Gökçen Havalimanı", "ilce": "Pendik", "enlem": 40.8986, "boylam": 29.3092, "cevirme": 5,
     "neden": "havalimanı giriş-çıkışı sabit çevirme noktası"},
]
(BURASI / "ozel_noktalar.json").write_text(json.dumps(OZEL, ensure_ascii=False, indent=1), encoding="utf-8")
