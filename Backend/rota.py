"""Rota: arabanın gerçek sokaklardan gideceği yol, süresi ve korsan ücreti.

- Hangi sokaklardan gidileceğini OSRM verir (yolun çizgisi).
- Süreyi OSRM'e bırakmayız: her yol parçası, İBB trafik tablosundaki
  gerçek ölçülmüş hızla, oyuncunun oyun saatine göre zamanlanır.
  Uzun yolculukta saat ilerledikçe trafik de değişir.
- Ücret korsan kademesiyle hesaplanır (kuruş).
Bütün değerler ayardır; ileride panelden değişecek.
"""

import csv
import json
import math
import urllib.request
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from pathlib import Path

from zaman import OyunZamani

BURASI = Path(__file__).parent


@dataclass(frozen=True)
class RotaAyarlari:
    # Geliştirmede OSRM'in herkese açık deneme sunucusu; yayında kendi sunucumuz.
    osrm_adres: str = "https://router.project-osrm.org"
    trafik_tablosu: Path = BURASI / "veri" / "trafik_tablosu.csv"
    # Hangi ay hangi mevsimin trafik verisini kullanır.
    kis_aylari: frozenset[int] = frozenset({11, 12, 1, 2, 3, 4})
    # Trafik tablosunda verisi olmayan karede OSRM'in tahmini hızı kullanılır,
    # ama bu sınırların dışına çıkmaz (km/s).
    en_dusuk_hiz: float = 15.0
    en_yuksek_hiz: float = 110.0
    zaman_asimi_sn: float = 15.0


@dataclass(frozen=True)
class UcretAyarlari:
    en_az_kurus: int = 400_00
    # (bu km'ye kadar, km başına kuruş); son kademe sınırsız.
    kademeler: tuple[tuple[float, int], ...] = (
        (10.0, 30_00),
        (30.0, 26_00),
        (math.inf, 23_00),
    )


@dataclass(frozen=True)
class Rota:
    noktalar: list[tuple[float, float]]  # (enlem, boylam), araba bunları takip eder
    mesafe_m: float
    sure_dk: float  # oyun dakikası
    ucret_kurus: int
    parca_sureleri_dk: list[float] = field(repr=False)  # her nokta arası


class RotaBulunamadi(Exception):
    pass


# --- Trafik tablosu ---------------------------------------------------------

_BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz"


def geohash(enlem: float, boylam: float, hassasiyet: int = 6) -> str:
    enl, boy = [-90.0, 90.0], [-180.0, 180.0]
    sonuc, bit, deger, boylam_sirasi = [], 0, 0, True
    while len(sonuc) < hassasiyet:
        aralik, x = (boy, boylam) if boylam_sirasi else (enl, enlem)
        orta = (aralik[0] + aralik[1]) / 2
        if x >= orta:
            deger = (deger << 1) | 1
            aralik[0] = orta
        else:
            deger <<= 1
            aralik[1] = orta
        boylam_sirasi = not boylam_sirasi
        bit += 1
        if bit == 5:
            sonuc.append(_BASE32[deger])
            bit, deger = 0, 0
    return "".join(sonuc)


class TrafikTablosu:
    """(geohash, mevsim, gün, saat) -> tipik hız (km/s)."""

    def __init__(self, dosya: Path):
        self._hiz: dict[tuple[str, str, int, int], float] = {}
        with dosya.open(newline="", encoding="utf-8") as f:
            for s in csv.DictReader(f):
                anahtar = (s["geohash"], s["mevsim"], int(s["gun"]), int(s["saat"]))
                self._hiz[anahtar] = float(s["hiz"])

    def hiz(self, gh: str, mevsim: str, gun: int, saat: int) -> float | None:
        return self._hiz.get((gh, mevsim, gun, saat))


_tablo: TrafikTablosu | None = None


def trafik_tablosu(ayarlar: RotaAyarlari) -> TrafikTablosu:
    global _tablo
    if _tablo is None:
        _tablo = TrafikTablosu(ayarlar.trafik_tablosu)
    return _tablo


# --- OSRM -------------------------------------------------------------------

def _osrm_rota(baslangic: tuple[float, float], varis: tuple[float, float],
               ayarlar: RotaAyarlari) -> dict:
    (e1, b1), (e2, b2) = baslangic, varis
    adres = (f"{ayarlar.osrm_adres}/route/v1/driving/{b1},{e1};{b2},{e2}"
             "?overview=full&geometries=geojson&annotations=distance,duration")
    istek = urllib.request.Request(adres, headers={"User-Agent": "routing-dev-client"})
    with urllib.request.urlopen(istek, timeout=ayarlar.zaman_asimi_sn) as yanit:
        veri = json.load(yanit)
    if veri.get("code") != "Ok" or not veri.get("routes"):
        raise RotaBulunamadi(veri.get("code", "bilinmiyor"))
    return veri["routes"][0]


# --- Hesap ------------------------------------------------------------------

def korsan_ucreti(mesafe_m: float, ayarlar: UcretAyarlari = UcretAyarlari()) -> int:
    km = mesafe_m / 1000
    toplam, alt = 0.0, 0.0
    for ust, km_basi in ayarlar.kademeler:
        if km <= alt:
            break
        toplam += (min(km, ust) - alt) * km_basi
        alt = ust
    return max(ayarlar.en_az_kurus, round(toplam))


def rota_bul(baslangic: tuple[float, float], varis: tuple[float, float],
             simdi: OyunZamani,
             ayarlar: RotaAyarlari = RotaAyarlari(),
             ucret_ayarlari: UcretAyarlari = UcretAyarlari()) -> Rota:
    """baslangic/varis: (enlem, boylam). simdi: yolculuğun başladığı oyun anı."""
    osrm = _osrm_rota(baslangic, varis, ayarlar)
    noktalar = [(e, b) for b, e in osrm["geometry"]["coordinates"]]
    ann = osrm["legs"][0]["annotation"]
    tablo = trafik_tablosu(ayarlar)

    an = datetime(simdi.tarih.year, simdi.tarih.month, simdi.tarih.day,
                  simdi.saat, simdi.dakika)
    sureler: list[float] = []
    for i, (mesafe, osrm_sure) in enumerate(zip(ann["distance"], ann["duration"])):
        if mesafe <= 0:
            sureler.append(0.0)
            continue
        (e1, b1), (e2, b2) = noktalar[i], noktalar[i + 1]
        gh = geohash((e1 + e2) / 2, (b1 + b2) / 2)
        mevsim = "kis" if an.month in ayarlar.kis_aylari else "yaz"
        hiz = tablo.hiz(gh, mevsim, an.weekday(), an.hour)
        if hiz is None:
            hiz = (mesafe / 1000) / (osrm_sure / 3600) if osrm_sure > 0 else ayarlar.en_dusuk_hiz
        hiz = min(ayarlar.en_yuksek_hiz, max(ayarlar.en_dusuk_hiz, hiz))
        dk = (mesafe / 1000) / hiz * 60
        sureler.append(dk)
        an += timedelta(minutes=dk)

    mesafe_m = float(osrm["distance"])
    return Rota(
        noktalar=noktalar,
        mesafe_m=mesafe_m,
        sure_dk=sum(sureler),
        ucret_kurus=korsan_ucreti(mesafe_m, ucret_ayarlari),
        parca_sureleri_dk=sureler,
    )
