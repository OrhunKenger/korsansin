"""İBB saatlik toplu ulaşım verisinden (Ekim 2024) ilçe bazında saatlik yolcu profili çıkarır.

Girdi: ham/toplu_ulasim_202410.csv (data.ibb.gov.tr, hourly-public-transport-data-set)
Çıktı: ulasim_ilce_saat.json -> {ilce: {"toplam": n, "gunluk": n, "saat": [24 oran], "hafta_ici": [24], "hafta_sonu": [24]}}
Not: "town" sütunu, binişin yapıldığı ilçe (durak/istasyon ilçesi).
"""

import csv
import datetime
import json
import sys
from collections import defaultdict
from pathlib import Path

BURASI = Path(__file__).resolve().parent
GIRDI = BURASI / "ham" / "toplu_ulasim_202410.csv"
CIKTI = BURASI / "ulasim_ilce_saat.json"

hici = defaultdict(lambda: [0] * 24)
hsonu = defaultdict(lambda: [0] * 24)
gunler_hici, gunler_hsonu = set(), set()

with GIRDI.open(encoding="utf-8", newline="") as f:
    for r in csv.DictReader(f):
        ilce = (r["town"] or "").strip().upper()
        if not ilce:
            continue
        try:
            saat = int(r["transition_hour"])
            n = int(r["number_of_passage"])
        except ValueError:
            continue
        tarih = r["transition_date"]
        hs = datetime.date.fromisoformat(tarih).weekday() >= 5
        (hsonu if hs else hici)[ilce][saat] += n
        (gunler_hsonu if hs else gunler_hici).add(tarih)

sonuc = {}
for ilce in sorted(set(hici) | set(hsonu)):
    a, b = hici[ilce], hsonu[ilce]
    toplam = sum(a) + sum(b)
    gun = len(gunler_hici) + len(gunler_hsonu)
    sonuc[ilce] = {
        "toplam": toplam,
        "gunluk": round(toplam / gun),
        "hafta_ici_gunluk": round(sum(a) / max(1, len(gunler_hici))),
        "hafta_sonu_gunluk": round(sum(b) / max(1, len(gunler_hsonu))),
        "hafta_ici": [round(x / max(1, sum(a)), 4) for x in a],
        "hafta_sonu": [round(x / max(1, sum(b)), 4) for x in b],
    }
CIKTI.write_text(json.dumps(sonuc, ensure_ascii=False, indent=1), encoding="utf-8")
sys.stdout.reconfigure(encoding="utf-8")
print(len(sonuc), "ilçe;", len(gunler_hici), "hafta içi +", len(gunler_hsonu), "hafta sonu günü")
for ilce, v in sorted(sonuc.items(), key=lambda x: -x[1]["gunluk"]):
    tepe = max(range(24), key=lambda h: v["hafta_ici"][h])
    gece = sum(v["hafta_sonu"][h] for h in (0, 1, 2, 3, 4))
    print(f"{ilce:15} günlük {v['gunluk']:>8}  hi tepe {tepe:02d}:00  hs gece(00-05) %{gece*100:.1f}")
