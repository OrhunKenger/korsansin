"""Korsan duraklarını ve çevirme noktası havuzunu Supabase'e yükler.

1. Verilen SQL dosyalarını sırayla çalıştırır (migration'lar; tekrar çalıştırılabilir).
2. veri/duraklar.json → duraklar (id'ye göre eklenir ya da güncellenir; üyelikler bağlı olduğu için silinmez)
3. veri/cevirme_noktalari.json → cevirme_noktalari (baştan yazılır; oyun günü bunlardan tohumla seçer)

Kullanım: .venv/Scripts/python.exe -I araclar/korsan_yukle.py [migration.sql ...]
"""

import json
import sys
from pathlib import Path

import psycopg
from psycopg.types.json import Json

BURASI = Path(__file__).parent.parent
PROJE = "xzcfhxrduooziagpxjta"
SUNUCU = "aws-0-eu-central-1.pooler.supabase.com"


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    sifre = (Path.home() / ".supabase-korsansin-db").read_text().strip()
    with psycopg.connect(host=SUNUCU, port=5432, dbname="postgres", user=f"postgres.{PROJE}",
                         password=sifre, sslmode="require") as bag, bag.cursor() as c:
        for dosya in sys.argv[1:]:
            c.execute(Path(dosya).read_text(encoding="utf-8"))
            print(f"çalıştırıldı: {Path(dosya).name}")

        duraklar = json.loads((BURASI / "veri" / "duraklar.json").read_text(encoding="utf-8"))
        c.executemany(
            """insert into public.duraklar (id, ad, ilce, semt, buyukluk, yogunluk, guvenilirlik, komisyon,
                 kira_gunluk_kurus, en_az_onur, site, ilan, sahip)
               values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
               on conflict (id) do update set ad = excluded.ad, ilce = excluded.ilce, semt = excluded.semt,
                 buyukluk = excluded.buyukluk, yogunluk = excluded.yogunluk, guvenilirlik = excluded.guvenilirlik,
                 komisyon = excluded.komisyon, kira_gunluk_kurus = excluded.kira_gunluk_kurus,
                 en_az_onur = excluded.en_az_onur, site = excluded.site, ilan = excluded.ilan,
                 sahip = excluded.sahip""",
            [(d["id"], d["ad"], d["ilce"], d["semt"], d["buyukluk"], d["yogunluk"], d["guvenilirlik"],
              d["komisyon"], d["kira_gunluk_kurus"], d["en_az_onur"], d["site"], d["ilan"], Json(d["sahip"]))
             for d in duraklar])

        dosya = BURASI / "veri" / "cevirme_noktalari.json"
        if dosya.exists():
            noktalar = json.loads(dosya.read_text(encoding="utf-8"))
            c.execute("delete from public.cevirme_noktalari")
            c.executemany(
                "insert into public.cevirme_noktalari (id, tur, ad, ilce, enlem, boylam) values (%s, %s, %s, %s, %s, %s)",
                [(i + 1, n["tur"], n["ad"], n["ilce"], n["enlem"], n["boylam"]) for i, n in enumerate(noktalar)])

        for tablo in ("duraklar", "cevirme_noktalari"):
            c.execute(f"select count(*) from public.{tablo}")
            print(tablo, c.fetchone()[0])


if __name__ == "__main__":
    main()
