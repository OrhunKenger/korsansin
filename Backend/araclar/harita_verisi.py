"""Haritanın kendi katmanları için veri üretir (OpenStreetMap'ten).

Çıktı (iOS uygulamasına gömülür, ileride sunucudan gelecek):
  turkiye.geojson     Türkiye sınırı (karasuları dahil).
  maske.geojson       Türkiye dışını tamamen örten düz katman (Türkiye delik).
  iller.geojson       81 il poligonu (ad, renk numarası, etiket noktası, kutu).
  il_adlari.geojson   İl adlarının etiket noktaları.
  ilceler.geojson     İstanbul'un 39 ilçe poligonu (ad, renk, etiket, kutu).
  ilce_adlari.geojson İstanbul'un 39 ilçesinin adı ve etiket noktası.
  yerler.geojson      Oyunun yerleri: devlet hastanesi, AVM, stadyum,
                      havalimanı, polis karakolu (her biri "tur" alanıyla).

Kullanım: python -I araclar/harita_verisi.py <cikti_klasoru>
"""

import json
import sys
import time
import urllib.error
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


def getir(adres: str, veri: bytes | None = None, deneme: int = 4) -> dict:
    # Overpass yoğunken ara sıra 502/504 veriyor: bekleyip yeniden dener.
    for i in range(deneme):
        try:
            istek = urllib.request.Request(adres, data=veri, headers=UA)
            with urllib.request.urlopen(istek, timeout=180) as yanit:
                return json.load(yanit)
        except urllib.error.HTTPError as hata:
            if hata.code not in (429, 502, 503, 504) or i == deneme - 1:
                raise
            time.sleep(10 * (i + 1))
    raise RuntimeError("ulaşılamadı")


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


SIYASI_SORGU = """
[out:json][timeout:120];
area["ISO3166-1"="TR"]["admin_level"="2"]->.tr;
relation["boundary"="administrative"]["admin_level"="4"]["ISO3166-2"~"^TR-"](area.tr);
out ids tags;
area["name"="İstanbul"]["admin_level"="4"]->.ist;
relation["boundary"="administrative"]["admin_level"="6"](area.ist);
out ids tags;
"""

# Siyasi harita renk sayısı; komşu iki bölge aynı renk sıra numarasını almaz.
# Renklerin kendisi uygulamada (renk numarası -> renk), burada sadece numara.
RENK_SAYISI = 7


def poligonlar(g: dict) -> list:
    return g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]


def komsuluklar(bolgeler: list[dict], yakinlik: float) -> list[set[int]]:
    """İki bölgenin sınır noktaları birbirine çok yakınsa komşu sayılır."""
    izgara: dict[tuple[int, int], set[int]] = {}
    for i, b in enumerate(bolgeler):
        for p in poligonlar(b["geometry"]):
            for x, y in p[0]:
                izgara.setdefault((int(x / yakinlik), int(y / yakinlik)), set()).add(i)
    komsu = [set() for _ in bolgeler]
    for (gx, gy), uyeler in izgara.items():
        yakin = set(uyeler)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                yakin |= izgara.get((gx + dx, gy + dy), set())
        for i in uyeler:
            komsu[i] |= yakin - {i}
    return komsu


def boya(bolgeler: list[dict], yakinlik: float) -> None:
    """Açgözlü renklendirme: en çok komşusu olandan başlar, komşusunda olmayan ilk rengi verir."""
    komsu = komsuluklar(bolgeler, yakinlik)
    renk: dict[int, int] = {}
    for i in sorted(range(len(bolgeler)), key=lambda i: -len(komsu[i])):
        kullanilan = {renk[k] for k in komsu[i] if k in renk}
        renk[i] = next(r for r in range(RENK_SAYISI * 3) if r not in kullanilan) % RENK_SAYISI
    for i, b in enumerate(bolgeler):
        b["properties"]["renk"] = renk[i]


def siyasi_bolgeler(idler: list[int], esik: float) -> list[dict]:
    """Nominatim'den sınır poligonu + etiket noktası + kutu."""
    sonuc = []
    for i in range(0, len(idler), 40):
        parca = ",".join(f"R{x}" for x in idler[i:i + 40])
        p = urllib.parse.urlencode({"osm_ids": parca, "format": "jsonv2", "polygon_geojson": 1,
                                    "polygon_threshold": esik, "accept-language": "tr"})
        for e in getir(f"https://nominatim.openstreetmap.org/lookup?{p}"):
            g, k = e["geojson"], [float(v) for v in e["boundingbox"]]  # güney, kuzey, batı, doğu
            if g["type"] not in ("Polygon", "MultiPolygon"):
                continue
            sonuc.append({"type": "Feature", "geometry": g, "properties": {
                "ad": e.get("name") or e["display_name"].split(",")[0],
                "etiket": [float(e["lon"]), float(e["lat"])],
                "kutu": [k[2], k[0], k[3], k[1]],  # batı, güney, doğu, kuzey
            }})
        time.sleep(1.1)  # Nominatim kullanım kuralı: saniyede en fazla 1 istek
    return sonuc


def etiketler(bolgeler: list[dict]) -> list[dict]:
    return [{"type": "Feature", "geometry": {"type": "Point", "coordinates": b["properties"]["etiket"]},
             "properties": {"ad": b["properties"]["ad"]}} for b in bolgeler]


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

    # 2) Siyasi harita: 81 il ve İstanbul'un 39 ilçesi, renkleri ve etiketleriyle.
    rel = getir(OVERPASS, urllib.parse.urlencode({"data": SIYASI_SORGU}).encode())["elements"]
    il_id = [e["id"] for e in rel if e["tags"].get("admin_level") == "4"]
    ilce_id = [e["id"] for e in rel if e["tags"].get("admin_level") == "6"]
    iller = siyasi_bolgeler(il_id, 0.003)
    ilceler_p = siyasi_bolgeler(ilce_id, 0.0003)
    boya(iller, 0.05)
    boya(ilceler_p, 0.005)
    yaz(cikti / "iller.geojson", iller)
    yaz(cikti / "il_adlari.geojson", etiketler(iller))
    yaz(cikti / "ilceler.geojson", ilceler_p)
    print(f"il: {len(iller)}  ilce: {len(ilceler_p)}", file=sys.stderr)

    # 3) İlçe adları (etiket noktası) ve yerler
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
    yaz(cikti / "ilce_adlari.geojson", etiketler(ilceler_p))
    yaz(cikti / "yerler.geojson", yerler)
    print(sayac, file=sys.stderr)

    # 3) OSM'deki "AVM"ler gerçek AVM listesiyle ayıklanır (market, pasaj, çarşı çıkar).
    sys.path.insert(0, str(Path(__file__).parent))
    from avm_listesi import ayikla
    ayikla(cikti)

    # 4) Her yere ilçesi yazılır (haritada yerler sadece seçili ilçede görünür).
    from ilce_ata import ata
    ata(cikti)

    # 5) İstanbul seviyesinde her zaman görünen simge yerler.
    from onemli_isaretle import isaretle
    isaretle(cikti)


if __name__ == "__main__":
    main()
