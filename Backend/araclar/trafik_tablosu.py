"""İBB saatlik trafik verisinden oyunun trafik tablosunu çıkarır.

Girdi: veri/trafik_ham/traffic_density_YYYYMM.csv (İBB Açık Veri).
Çıktı: veri/trafik_tablosu.csv

Her kare (geohash, ~1 km) için:
- serbest_hiz: o karenin trafiksiz hızı (saatlik ortalama hızların 90. yüzdeliği)
- her mevsim (kis/yaz) x haftanın günü (0=Pazartesi) x saat için
  tipik ortalama hız (medyan) ve akış oranı = hiz / serbest_hiz (0..1).
Oyun, arabanın hızını yolun hızıyla bu oranı çarparak bulur.

Kullanım: python -I araclar/trafik_tablosu.py veri/trafik_ham veri/trafik_tablosu.csv
"""

import csv
import statistics
import sys
from collections import defaultdict
from datetime import datetime
from pathlib import Path

# Ay -> mevsim. Şimdilik iki ay var: Ocak (kış), Temmuz (yaz).
MEVSIM = {1: "kis", 2: "kis", 12: "kis", 6: "yaz", 7: "yaz", 8: "yaz"}

# Bir karede bir saatte bundan az araç varsa ölçüm güvenilmez, alınmaz.
EN_AZ_ARAC = 3
# Bir (kare, mevsim, gün, saat) hücresi için en az bu kadar ölçüm olmalı.
EN_AZ_OLCUM = 2


def oku(klasor: Path):
    hizlar = defaultdict(list)  # (geohash, mevsim, gun, saat) -> [hiz]
    tum_hizlar = defaultdict(list)  # geohash -> [hiz]
    konum = {}
    atlanan = 0
    for dosya in sorted(klasor.glob("traffic_density_*.csv")):
        # utf-8-sig: bazı aylar dosya başında BOM ile geliyor (Ocak 2025 gibi).
        with dosya.open(newline="", encoding="utf-8-sig") as f:
            for satir in csv.DictReader(f):
                try:
                    zaman = datetime.strptime(satir["DATE_TIME"], "%Y-%m-%d %H:%M:%S")
                    hiz = float(satir["AVERAGE_SPEED"])
                    arac = int(satir["NUMBER_OF_VEHICLES"])
                    gh = satir["GEOHASH"]
                except (ValueError, KeyError):
                    atlanan += 1
                    continue
                mevsim = MEVSIM.get(zaman.month)
                if mevsim is None or arac < EN_AZ_ARAC or hiz <= 0:
                    atlanan += 1
                    continue
                hizlar[(gh, mevsim, zaman.weekday(), zaman.hour)].append(hiz)
                tum_hizlar[gh].append(hiz)
                konum.setdefault(gh, (satir["LATITUDE"], satir["LONGITUDE"]))
        print(f"okundu: {dosya.name}", file=sys.stderr)
    return hizlar, tum_hizlar, konum, atlanan


def yuzdelik(degerler: list[float], oran: float) -> float:
    s = sorted(degerler)
    return s[min(len(s) - 1, int(oran * len(s)))]


def main() -> None:
    girdi, cikti = Path(sys.argv[1]), Path(sys.argv[2])
    hizlar, tum_hizlar, konum, atlanan = oku(girdi)
    serbest = {gh: yuzdelik(h, 0.90) for gh, h in tum_hizlar.items()}

    yazilan = 0
    with cikti.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["geohash", "enlem", "boylam", "mevsim", "gun", "saat",
                    "hiz", "serbest_hiz", "akis", "olcum"])
        for (gh, mevsim, gun, saat), h in sorted(hizlar.items()):
            if len(h) < EN_AZ_OLCUM:
                continue
            hiz = statistics.median(h)
            akis = min(1.0, hiz / serbest[gh])
            enlem, boylam = konum[gh]
            w.writerow([gh, enlem, boylam, mevsim, gun, saat,
                        round(hiz, 1), round(serbest[gh], 1), round(akis, 3), len(h)])
            yazilan += 1

    print(f"kare: {len(serbest)}  satir: {yazilan}  atlanan ham satir: {atlanan}",
          file=sys.stderr)


if __name__ == "__main__":
    main()
