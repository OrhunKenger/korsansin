"""Gemini'de üretilen şoför yüzlerini oyuna yükler.

Backend/veri/yuzler/ham/<cinsiyet>-<yas_bandi>-<no>.jpeg|png dosyalarını alır:
1. Kare kırpar (yüz üstte olduğu için dikeyde üste yakın), boyut_px'e küçültür, WebP yapar.
2. Supabase Storage "yuzler" kovasına yükler ve "yuzler" tablosuna satır ekler.
3. Yüklenen ham dosyayı ham/yuklendi/ altına taşır (tekrar yüklenmez).
Havuz ust_sinir'e ulaştıysa hiçbir şey yüklemez.

Anahtar: ~/.supabase-token ile Supabase yönetim API'sinden service_role anahtarı alınır (ekrana yazılmaz).
Kullanım: py -3.11 Backend/araclar/yuz_otomasyonu/yukle.py
"""

import io
import json
import re
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

from PIL import Image

BURASI = Path(__file__).resolve().parent
KOK = BURASI.parent.parent.parent  # Korsansın
HAM = KOK / "Backend" / "veri" / "yuzler" / "ham"
YUKLENDI = HAM / "yuklendi"
AYAR = json.loads((BURASI / "ayarlar.json").read_text(encoding="utf-8"))
AD = re.compile(r"^(erkek|kadin)-(genc|orta|yasli)-\w+\.(jpe?g|png|webp)$", re.I)


def istek(url, yontem="GET", veri=None, basliklar=None):
    r = urllib.request.Request(url, data=veri, method=yontem, headers=basliklar or {})
    with urllib.request.urlopen(r, timeout=60) as y:
        return y.read()


def anahtarlar():
    token = (Path.home() / ".supabase-token").read_text().strip()
    liste = json.loads(istek(f"https://api.supabase.com/v1/projects/{AYAR['proje']}/api-keys?reveal=true",
                             basliklar={"Authorization": f"Bearer {token}"}))
    servis = next(k["api_key"] for k in liste if k.get("name") == "service_role")
    return f"https://{AYAR['proje']}.supabase.co", servis


def kare_webp(yol: Path) -> bytes:
    with Image.open(yol) as g:
        g = g.convert("RGB")
        w, h = g.size
        k = min(w, h)
        x = (w - k) // 2
        y = int((h - k) * 0.2)  # yüz üstte: dikeyde üste yakın kırp
        g = g.crop((x, y, x + k, y + k)).resize((AYAR["boyut_px"], AYAR["boyut_px"]), Image.LANCZOS)
        b = io.BytesIO()
        g.save(b, "WEBP", quality=AYAR["webp_kalite"], method=6)
        return b.getvalue()


def main():
    dosyalar = sorted(p for p in HAM.iterdir() if p.is_file() and AD.match(p.name)) if HAM.exists() else []
    if not dosyalar:
        print("yüklenecek yüz yok")
        return
    adres, servis = anahtarlar()
    ortak = {"apikey": servis, "Authorization": f"Bearer {servis}"}

    # Havuzdaki yüz sayısı (HEAD + count=exact: Content-Range "*/n").
    r = urllib.request.Request(f"{adres}/rest/v1/yuzler?select=id", method="HEAD",
                               headers={**ortak, "Prefer": "count=exact"})
    with urllib.request.urlopen(r, timeout=60) as y:
        mevcut = int(y.headers.get("Content-Range", "*/0").split("/")[-1])
    if mevcut >= AYAR["ust_sinir"]:
        print(f"havuz dolu ({mevcut}/{AYAR['ust_sinir']}), yüklenmedi")
        return

    YUKLENDI.mkdir(parents=True, exist_ok=True)
    yuklenen = 0
    for p in dosyalar[: AYAR["ust_sinir"] - mevcut]:
        m = AD.match(p.name)
        cinsiyet, bant = m.group(1).lower(), m.group(2).lower()
        dosya = f"{cinsiyet}/{bant}/{uuid.uuid4().hex[:12]}.webp"
        istek(f"{adres}/storage/v1/object/yuzler/{dosya}", "POST", kare_webp(p),
              {**ortak, "Content-Type": "image/webp", "x-upsert": "false"})
        istek(f"{adres}/rest/v1/yuzler", "POST",
              json.dumps({"cinsiyet": cinsiyet, "yas_bandi": bant, "dosya": dosya}).encode(),
              {**ortak, "Content-Type": "application/json", "Prefer": "return=minimal"})
        p.rename(YUKLENDI / p.name)
        yuklenen += 1
        print(f"yüklendi: {p.name} -> {dosya}")
    print(f"toplam {yuklenen} yüz yüklendi, havuz {mevcut + yuklenen}")


if __name__ == "__main__":
    try:
        main()
    except urllib.error.HTTPError as e:
        print("HATA", e.code, e.read()[:300].decode(errors="replace"))
        sys.exit(1)
