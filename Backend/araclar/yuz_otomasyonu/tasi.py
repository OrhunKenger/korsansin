"""İndirilenler'deki en son Gemini görselini ham klasöre verilen adla taşır.

Kullanım: py -3.11 tasi.py <dosya_adi>
Son 10 dakikada inmiş Gemini_Generated_Image_* yoksa hata verir.
"""

import sys
import time
from pathlib import Path

from yukle import AD, HAM

if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) != 2 or not AD.match(sys.argv[1]):
        print("HATA: geçersiz dosya adı")
        sys.exit(1)
    inenler = sorted((Path.home() / "Downloads").glob("Gemini_Generated_Image_*"),
                     key=lambda p: p.stat().st_mtime, reverse=True)
    if not inenler or time.time() - inenler[0].stat().st_mtime > 600:
        print("HATA: son 10 dakikada inen Gemini görseli yok")
        sys.exit(1)
    HAM.mkdir(parents=True, exist_ok=True)
    hedef = HAM / sys.argv[1]
    inenler[0].rename(hedef)
    print(f"taşındı: {hedef.name}")
