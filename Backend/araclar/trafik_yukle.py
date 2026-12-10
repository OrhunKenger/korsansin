"""Trafik tablosunu (veri/trafik_tablosu.csv) Supabase'teki public.trafik tablosuna yükler.

Tablo önce boşaltılır, sonra COPY ile tek seferde yüklenir.
Bağlantı şifresi ~/.supabase-korsansin-db dosyasından okunur (ekrana yazılmaz).
Kullanım: python -I araclar/trafik_yukle.py veri/trafik_tablosu.csv
"""

import csv
import sys
from pathlib import Path

import psycopg

PROJE = "xzcfhxrduooziagpxjta"
SUNUCU = "aws-0-eu-central-1.pooler.supabase.com"


def main() -> None:
    sifre = (Path.home() / ".supabase-korsansin-db").read_text().strip()
    with psycopg.connect(host=SUNUCU, port=5432, dbname="postgres", user=f"postgres.{PROJE}",
                         password=sifre, sslmode="require") as bag:
        with bag.cursor() as c:
            c.execute("truncate public.trafik")
            with c.copy("copy public.trafik (geohash, mevsim, gun, saat, hiz, serbest_hiz) from stdin") as kopya, \
                    open(sys.argv[1], encoding="utf-8", newline="") as f:
                for s in csv.DictReader(f):
                    kopya.write_row((s["geohash"], s["mevsim"], int(s["gun"]), int(s["saat"]),
                                     float(s["hiz"]), float(s["serbest_hiz"])))
            c.execute("select count(*), count(distinct geohash) from public.trafik")
            print("yüklendi:", c.fetchone())


if __name__ == "__main__":
    main()
