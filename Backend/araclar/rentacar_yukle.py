"""Rent a car verisini Supabase'e yükler.

1. Verilen SQL dosyalarını sırayla çalıştırır (migration'lar; hepsi tekrar çalıştırılabilir).
2. Backend/veri/rentacar.json → rentacar_firmalari, rentacar_subeleri
3. Backend/veri/arac_modelleri.csv → arac_modelleri
Satırlar id'ye göre eklenir ya da güncellenir (kiralamalar bunlara bağlı olduğu için silinmez).

Kullanım: .venv/Scripts/python.exe -I araclar/rentacar_yukle.py [migration.sql ...]
"""

import csv
import json
import sys
from pathlib import Path

import psycopg
from psycopg.types.json import Json  # noqa: F401  (ileride jsonb alanlar için)

BURASI = Path(__file__).parent.parent
PROJE = "xzcfhxrduooziagpxjta"
SUNUCU = "aws-0-eu-central-1.pooler.supabase.com"


def kurus(tl: str) -> int | None:
    return int(round(float(tl) * 100)) if tl.strip() else None


def main() -> None:
    sifre = (Path.home() / ".supabase-korsansin-db").read_text().strip()
    with psycopg.connect(host=SUNUCU, port=5432, dbname="postgres", user=f"postgres.{PROJE}",
                         password=sifre, sslmode="require") as bag, bag.cursor() as c:
        for dosya in sys.argv[1:]:
            c.execute(Path(dosya).read_text(encoding="utf-8"))
            print(f"çalıştırıldı: {Path(dosya).name}")

        veri = json.loads((BURASI / "veri" / "rentacar.json").read_text(encoding="utf-8"))
        c.executemany(
            """insert into public.rentacar_firmalari
               (id, ad, buyuk, renk, fiyat_carpani, korsana_goz_yumar, pay_orani, turler, yas_araligi, filo_araligi)
               values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
               on conflict (id) do update set ad = excluded.ad, buyuk = excluded.buyuk, renk = excluded.renk,
                 fiyat_carpani = excluded.fiyat_carpani, korsana_goz_yumar = excluded.korsana_goz_yumar,
                 pay_orani = excluded.pay_orani, turler = excluded.turler, yas_araligi = excluded.yas_araligi,
                 filo_araligi = excluded.filo_araligi""",
            [(f["id"], f["ad"], f["buyuk"], f["renk"], f["fiyat_carpani"], f["korsana_goz_yumar"], f["pay_orani"],
              f["turler"], f["yas_araligi"], f["filo_araligi"]) for f in veri["firmalar"]])
        c.executemany(
            """insert into public.rentacar_subeleri (id, firma_id, ilce, enlem, boylam) values (%s, %s, %s, %s, %s)
               on conflict (id) do update set firma_id = excluded.firma_id, ilce = excluded.ilce,
                 enlem = excluded.enlem, boylam = excluded.boylam""",
            [(s["id"], s["firma_id"], s["ilce"], s["enlem"], s["boylam"]) for s in veri["subeler"]])

        with (BURASI / "veri" / "arac_modelleri.csv").open(encoding="utf-8") as f:
            satirlar = list(csv.DictReader(f))
        c.executemany(
            """insert into public.arac_modelleri
               (id, ad, kategori, sinif, yakit, hibrit, depo, karma, konfor, dayaniklilik, ilk_yil, son_yil,
                genel_kurus, p05_kurus, p615_kurus)
               values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
               on conflict (id) do update set ad = excluded.ad, kategori = excluded.kategori, sinif = excluded.sinif,
                 yakit = excluded.yakit, hibrit = excluded.hibrit, depo = excluded.depo, karma = excluded.karma,
                 konfor = excluded.konfor, dayaniklilik = excluded.dayaniklilik, ilk_yil = excluded.ilk_yil,
                 son_yil = excluded.son_yil, genel_kurus = excluded.genel_kurus, p05_kurus = excluded.p05_kurus,
                 p615_kurus = excluded.p615_kurus""",
            [(int(r["id"]), r["ad"], r["kategori"], r["sinif"], r["yakit"], r["hibrit"] == "1", float(r["depo"]),
              float(r["karma"]), int(r["konfor"]), int(r["dayaniklilik"]), int(r["ilk"]), int(r["son"]),
              kurus(r["genel_tl"]), kurus(r["p05_tl"]), kurus(r["p615_tl"])) for r in satirlar])

        for tablo in ("rentacar_firmalari", "rentacar_subeleri", "arac_modelleri"):
            c.execute(f"select count(*) from public.{tablo}")
            print(tablo, c.fetchone()[0])


if __name__ == "__main__":
    main()
