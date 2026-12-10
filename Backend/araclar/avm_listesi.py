"""Haritadaki AVM'leri gerçek AVM listesiyle ayıklar.

OpenStreetMap'te "AVM" diye işaretlenen her şey AVM değil (market, pasaj, çarşı).
Gerçek liste: veri/avm_listesi.txt (ilçe | ad). Her liste satırı için:
  1. OSM'deki AVM'lerde adı eşleşen ve doğru ilçede olan nokta aranır.
  2. Bulunamazsa Nominatim'de "ad, ilçe, İstanbul" diye aranır (saniyede en fazla 1 istek).
Bulunamayanlar ekrana yazılır. Diğer yer türlerine dokunulmaz.

Kullanım: python -I araclar/avm_listesi.py <Veri klasörü>
"""

import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

BURASI = Path(__file__).parent.parent
LISTE = BURASI / "veri" / "avm_listesi.txt"
NOMINATIM = "https://nominatim.openstreetmap.org/search"
UA = {"User-Agent": "map-dev-client"}
# Eşleşme için liste adı OSM adının en az bu oranı kadar olmalı (Silivri ≠ Silivri Gece Pazarı).
EN_AZ_ORAN = 0.6
GENEL = r"\b(avm|avym|a v m|alisveris ve yasam merkezi|alisveris ve eglence merkezi|alisveris merkezi|mall|istanbul|outlet center|outlet|center|centre|shopping)\b"


def norm(s: str) -> str:
    s = s.replace("İ", "i").replace("I", "ı").lower()
    s = s.translate(str.maketrans("çğıöşüâ", "cgiosua"))
    s = re.sub(r"[^a-z0-9 ]", " ", s)
    s = re.sub(GENEL, " ", s)
    return re.sub(r"[^a-z0-9]", "", s)


def icinde(nokta: tuple[float, float], geometri: dict) -> bool:
    x, y = nokta
    cokgenler = geometri["coordinates"] if geometri["type"] == "MultiPolygon" else [geometri["coordinates"]]
    for cokgen in cokgenler:
        ic = False
        halka = cokgen[0]
        for (x1, y1), (x2, y2) in zip(halka, halka[1:] + halka[:1]):
            if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                ic = not ic
        if ic:
            return True
    return False


def nominatim(ad: str, ilce: str) -> tuple[float, float] | None:
    q = urllib.parse.urlencode({"q": f"{ad}, {ilce}, İstanbul", "format": "jsonv2", "limit": 1, "countrycodes": "tr"})
    with urllib.request.urlopen(urllib.request.Request(f"{NOMINATIM}?{q}", headers=UA), timeout=60) as y:
        sonuc = json.load(y)
    time.sleep(1.1)
    return (float(sonuc[0]["lon"]), float(sonuc[0]["lat"])) if sonuc else None


def ayikla(veri: Path) -> None:
    yerler = json.loads((veri / "yerler.geojson").read_text(encoding="utf-8"))
    ilceler = {o["properties"]["ad"]: o["geometry"]
               for o in json.loads((veri / "ilceler.geojson").read_text(encoding="utf-8"))["features"]}
    osm = [o for o in yerler["features"] if o["properties"]["tur"] == "avm"]
    liste = [tuple(p.strip() for p in s.split("|")) for s in LISTE.read_text(encoding="utf-8").splitlines()
             if "|" in s and not s.startswith("#")]

    yeni, bulunamayan, nomdan = [], [], []
    for ilce, ad in liste:
        anahtar = norm(ad)
        sinir = ilceler.get(ilce)
        aday = None
        for o in osm:
            n = norm(o["properties"]["ad"])
            if not n or anahtar not in n or len(anahtar) < EN_AZ_ORAN * len(n):
                continue
            if sinir and not icinde(tuple(o["geometry"]["coordinates"]), sinir):
                continue
            aday = tuple(o["geometry"]["coordinates"])
            break
        if aday is None:
            aday = nominatim(ad, ilce)
            if aday and sinir and not icinde(aday, sinir):
                aday = None
            if aday:
                nomdan.append(ad)
        if aday is None:
            bulunamayan.append(f"{ilce} | {ad}")
            continue
        yeni.append({"type": "Feature", "geometry": {"type": "Point", "coordinates": list(aday)},
                     "properties": {"ad": ad, "tur": "avm"}})

    yerler["features"] = [o for o in yerler["features"] if o["properties"]["tur"] != "avm"] + yeni
    (veri / "yerler.geojson").write_text(json.dumps(yerler, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"AVM: {len(yeni)}/{len(liste)} (Nominatim'den {len(nomdan)})")
    print("Nominatim'den:", nomdan)
    print("Bulunamayan:", bulunamayan)


if __name__ == "__main__":
    ayikla(Path(sys.argv[1]))
