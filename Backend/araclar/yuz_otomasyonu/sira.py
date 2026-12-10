"""Gece yüz görevinin yardımcısı.

  py -3.11 sira.py           -> sıradaki yüzün türü (havuzda en eksik olan), yaş aralığı, dosya adı ve
                                 tekrar edilmemesi gereken son yüzlerin tarifleri (JSON). Havuz doluysa {"dur": true}.
  py -3.11 sira.py kaydet <slot> "<kısa tarif>"
                              -> üretilen yüzün tarifini geçmişe yazar (bir sonraki yüz farklı olsun diye).
"""

import json
import sys
import time
from pathlib import Path

from yukle import AYAR, HAM, YUKLENDI, anahtarlar, istek  # noqa: F401

BURASI = Path(__file__).resolve().parent
GECMIS = BURASI / "gecmis.jsonl"


def havuz_sayilari():
    adres, servis = anahtarlar()
    satirlar = json.loads(istek(f"{adres}/rest/v1/yuzler?select=cinsiyet,yas_bandi",
                                basliklar={"apikey": servis, "Authorization": f"Bearer {servis}"}))
    say = {s: 0 for s in AYAR["hedef_dagilim"]}
    for r in satirlar:
        say[f"{r['cinsiyet']}-{r['yas_bandi']}"] = say.get(f"{r['cinsiyet']}-{r['yas_bandi']}", 0) + 1
    # Üretilip henüz yüklenmemiş olanlar da sayılır.
    if HAM.exists():
        for p in HAM.iterdir():
            if p.is_file():
                slot = "-".join(p.name.split("-")[:2])
                if slot in say:
                    say[slot] += 1
    return say, len(satirlar)


def gecmis():
    if not GECMIS.exists():
        return []
    return [json.loads(s) for s in GECMIS.read_text(encoding="utf-8").splitlines() if s.strip()]


def sira():
    say, toplam = havuz_sayilari()
    if toplam >= AYAR["ust_sinir"]:
        return {"dur": True, "neden": f"havuz dolu ({toplam}/{AYAR['ust_sinir']})"}
    hepsi = sum(say.values()) + 1
    # Hedef orana göre en eksik tür.
    slot = max(AYAR["hedef_dagilim"], key=lambda s: AYAR["hedef_dagilim"][s] * hepsi - say[s])
    cinsiyet, bant = slot.split("-")
    return {
        "dur": False,
        "slot": slot,
        "cinsiyet": "erkek" if cinsiyet == "erkek" else "kadın",
        "yas_araligi": AYAR["yas_araligi"][bant],
        "dosya_adi": f"{slot}-{time.strftime('%Y%m%d%H%M%S')}.jpeg",
        "ham_klasor": str(HAM),
        "kacinilacak": [g["tarif"] for g in gecmis()[-AYAR["kacinilacak_son"]:] if g["slot"] == slot],
        "havuz": say,
    }


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) >= 4 and sys.argv[1] == "kaydet":
        with GECMIS.open("a", encoding="utf-8") as f:
            f.write(json.dumps({"an": time.strftime("%Y-%m-%d %H:%M"), "slot": sys.argv[2],
                                "tarif": sys.argv[3]}, ensure_ascii=False) + "\n")
        print("kaydedildi")
    else:
        print(json.dumps(sira(), ensure_ascii=False, indent=2))
