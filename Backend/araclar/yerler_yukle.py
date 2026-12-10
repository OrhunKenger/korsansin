"""Haritadaki yerleri (yerler.geojson) Supabase'teki public.yerler tablosuna yükler.

Tablo boşaltılıp baştan doldurulur. Adı olmayan yerler alınmaz.
Kullanım: python -I araclar/yerler_yukle.py <yerler.geojson>
"""

import json
import sys
from pathlib import Path

import psycopg

PROJE = "xzcfhxrduooziagpxjta"
SUNUCU = "aws-0-eu-central-1.pooler.supabase.com"


def main() -> None:
    veri = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    satirlar = [(o["properties"]["ad"], o["properties"]["tur"],
                 o["geometry"]["coordinates"][1], o["geometry"]["coordinates"][0])
                for o in veri["features"] if o["properties"].get("ad") and o["properties"]["tur"] != "rentacar"]
    sifre = (Path.home() / ".supabase-korsansin-db").read_text().strip()
    with psycopg.connect(host=SUNUCU, port=5432, dbname="postgres", user=f"postgres.{PROJE}",
                         password=sifre, sslmode="require") as bag, bag.cursor() as c:
        c.execute("truncate public.yerler restart identity")
        c.executemany("insert into public.yerler (ad, tur, enlem, boylam) values (%s, %s, %s, %s)", satirlar)
        c.execute("select tur, count(*) from public.yerler group by tur order by 1")
        print(c.fetchall())


if __name__ == "__main__":
    main()
