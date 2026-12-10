"""Haritanın kendi katmanları için veri üretir (OpenStreetMap'ten).

Çıktı (iOS uygulamasına gömülür, ileride sunucudan gelecek):
  turkiye.geojson     Türkiye sınırı (karasuları dahil).
  maske.geojson       Türkiye dışını tamamen örten düz katman (Türkiye delik).
  ilce_adlari.geojson İstanbul'un 39 ilçesinin adı ve etiket noktası.
  yerler.geojson      Oyunun yerleri: devlet hastanesi, AVM, stadyum,
                      havalimanı, polis karakolu (her biri "tur" alanıyla).

Kullanım: python -I araclar/harita_verisi.py <cikti_klasoru>
"""

import json
import sys
import urllib.parse
import urllib.request
from pathlib import Path

UA = {"User-Agent": "map-dev-client"}
NOMINATIM = "https://nominatim.openstreetmap.org/search"
OVERPASS = "https://overpass-api.de/api/interpreter"

# Sadece yolcu taşıyan havalimanları (Atatürk 2019'dan beri yolcuya kapalı).
HAVALIMANLARI = {"IST", "SAW"}

SORGU = """
[out:json][timeout:120];
area["name"="İstanbul"]["admin_level"="4"]->.ist;
relation["boundary"="administrative"]["admin_level"="6"](area.ist);
out tags center;
(
  nwr["amenity"="hospital"]["name"~"Devlet Hastanesi|Devlet Hast\\\\.|Eğitim ve Araştırma Hastanesi|Şehir Hastanesi"](area.ist);
  nwr["shop"="mall"]["name"](area.ist);
  nwr["leisure"="stadium"]["name"](area.ist);
  nwr["aeroway"="aerodrome"]["iata"](area.ist);
  nwr["amenity"="police"](area.ist);
);
out tags center;
"""


def getir(adres: str, veri: bytes | None = None) -> dict:
    istek = urllib.request.Request(adres, data=veri, headers=UA)
    with urllib.request.urlopen(istek, timeout=180) as yanit:
        return json.load(yanit)


def nokta(e: dict) -> list[float] | None:
    if "lon" in e:
        return [e["lon"], e["lat"]]
    if "center" in e:
        return [e["center"]["lon"], e["center"]["lat"]]
    return None


def tur(t: dict) -> str | None:
    if t.get("admin_level") == "6":
        return "ilce"
    if t.get("amenity") == "hospital":
        return "hastane"
    if t.get("shop") == "mall":
        return "avm"
    if t.get("leisure") == "stadium":
        # Kapalı spor salonları stadyum sayılmaz.
        return None if "Salon" in t.get("name", "") else "stadyum"
    if t.get("aeroway") == "aerodrome":
        return "havalimani" if t.get("iata") in HAVALIMANLARI else None
    if t.get("amenity") == "police":
        return "karakol"
    return None


def yaz(dosya: Path, ozellikler: list[dict]) -> None:
    dosya.write_text(json.dumps({"type": "FeatureCollection", "features": ozellikler},
                                ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


def main() -> None:
    cikti = Path(sys.argv[1])
    cikti.mkdir(parents=True, exist_ok=True)

    # 1) Türkiye sınırı
    p = urllib.parse.urlencode({"country": "Turkey", "featureType": "country", "format": "geojson",
                                "polygon_geojson": 1, "polygon_threshold": 0.002, "limit": 1})
    tr = getir(f"{NOMINATIM}?{p}")["features"][0]
    yaz(cikti / "turkiye.geojson", [{"type": "Feature", "properties": {}, "geometry": tr["geometry"]}])

    # Maske: dünya dikdörtgeni, içinde Türkiye'nin şekli kadar delik.
    # Türkiye dışında hiçbir şey görünmesin diye her şeyin üstüne düz renkle çizilir.
    g = tr["geometry"]
    parcalar = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
    dunya = [[-180, -85], [180, -85], [180, 85], [-180, 85], [-180, -85]]
    maske = {"type": "Polygon", "coordinates": [dunya] + [p[0] for p in parcalar]}
    yaz(cikti / "maske.geojson", [{"type": "Feature", "properties": {}, "geometry": maske}])

    # 2) İlçeler ve yerler
    veri = getir(OVERPASS, urllib.parse.urlencode({"data": SORGU}).encode())
    ilceler, yerler, sayac = [], [], {}
    for e in veri["elements"]:
        t = e.get("tags", {})
        k, n = tur(t), nokta(e)
        if k is None or n is None:
            continue
        ozellik = {"type": "Feature", "geometry": {"type": "Point", "coordinates": n},
                   "properties": {"ad": t.get("name", ""), "tur": k}}
        (ilceler if k == "ilce" else yerler).append(ozellik)
        sayac[k] = sayac.get(k, 0) + 1
    yaz(cikti / "ilce_adlari.geojson", ilceler)
    yaz(cikti / "yerler.geojson", yerler)
    print(sayac, file=sys.stderr)


if __name__ == "__main__":
    main()
