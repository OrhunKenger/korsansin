"""Yolcu teklifi: arabaya yakın bir yerden, başka bir yere giden yolcu.

İlk oynanabilir döngü için sade sürüm (10.12): yolcunun sadece adı var;
özellikler, bahşiş ve kaçma sonra eklenecek. Yolculuklar haritadaki yerler
arasında olur (AVM, hastane, stadyum, havalimanı, meydan; karakol yok).
Bütün değerler ayardır.
"""

import json
import math
import random
from dataclasses import dataclass
from pathlib import Path

from rota import Rota, RotaAyarlari, UcretAyarlari, rota_bul
from zaman import OyunZamani, ileri

BURASI = Path(__file__).parent


@dataclass(frozen=True)
class TeklifAyarlari:
    yerler_dosyasi: Path = BURASI.parent / "iOS" / "Korsansin" / "Harita" / "Veri" / "yerler.geojson"
    yolculuk_turleri: frozenset[str] = frozenset({"avm", "hastane", "stadyum", "havalimani", "meydan"})
    # Yolcu, arabaya en yakın bu kadar yerin birinden çıkar.
    yakin_yer_sayisi: int = 8
    # Varış, alış yerinden kuş uçuşu bu aralıkta olur (km).
    en_az_km: float = 2.0
    en_fazla_km: float = 25.0
    adlar: tuple[str, ...] = (
        "Ahmet", "Mehmet", "Mustafa", "Ali", "Hüseyin", "Hasan", "İbrahim", "Murat", "Emre", "Burak",
        "Can", "Kerem", "Oğuz", "Serkan", "Volkan", "Yusuf", "Ömer", "Eren", "Barış", "Tolga",
        "Ayşe", "Fatma", "Emine", "Zeynep", "Elif", "Merve", "Büşra", "Esra", "Selin", "Derya",
        "Gamze", "Ceren", "Ebru", "Hülya", "Sevgi", "Nur", "İrem", "Damla", "Ece", "Pınar",
    )
    soyadlar: tuple[str, ...] = (
        "Yılmaz", "Kaya", "Demir", "Şahin", "Çelik", "Yıldız", "Yıldırım", "Öztürk", "Aydın", "Özdemir",
        "Arslan", "Doğan", "Kılıç", "Aslan", "Çetin", "Kara", "Koç", "Kurt", "Özkan", "Şimşek",
        "Polat", "Korkmaz", "Erdem", "Güneş", "Aksoy", "Tekin", "Bulut", "Avcı", "Uçar", "Tunç",
    )


@dataclass(frozen=True)
class Yer:
    ad: str
    tur: str
    enlem: float
    boylam: float


@dataclass(frozen=True)
class Teklif:
    yolcu_adi: str
    alis: Yer
    varis: Yer
    alisa_rota: Rota  # arabadan yolcuya (ücretsiz)
    yolculuk_rota: Rota  # yolcuyla varışa (ücret bundan)
    ucret_kurus: int


_yerler: dict[Path, list[Yer]] = {}


def yerler(ayarlar: TeklifAyarlari = TeklifAyarlari()) -> list[Yer]:
    if ayarlar.yerler_dosyasi not in _yerler:
        veri = json.loads(ayarlar.yerler_dosyasi.read_text(encoding="utf-8"))
        _yerler[ayarlar.yerler_dosyasi] = [
            Yer(o["properties"]["ad"], o["properties"]["tur"],
                o["geometry"]["coordinates"][1], o["geometry"]["coordinates"][0])
            for o in veri["features"]
            if o["properties"].get("ad")
        ]
    return [y for y in _yerler[ayarlar.yerler_dosyasi] if y.tur in ayarlar.yolculuk_turleri]


def kus_ucusu_km(e1: float, b1: float, e2: float, b2: float) -> float:
    r = 6371.0
    de, db = math.radians(e2 - e1), math.radians(b2 - b1)
    a = math.sin(de / 2) ** 2 + math.cos(math.radians(e1)) * math.cos(math.radians(e2)) * math.sin(db / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def teklif_uret(arac: tuple[float, float], simdi: OyunZamani,
                ayarlar: TeklifAyarlari = TeklifAyarlari(),
                rota_ayarlari: RotaAyarlari = RotaAyarlari(),
                ucret_ayarlari: UcretAyarlari = UcretAyarlari(),
                rastgele: random.Random | None = None) -> Teklif:
    """arac: arabanın (enlem, boylam) konumu. simdi: teklifin geldiği oyun anı."""
    r = rastgele or random.Random()
    hepsi = yerler(ayarlar)
    yakinlar = sorted(hepsi, key=lambda y: kus_ucusu_km(arac[0], arac[1], y.enlem, y.boylam))
    alis = r.choice(yakinlar[: ayarlar.yakin_yer_sayisi])
    adaylar = [y for y in hepsi
               if ayarlar.en_az_km <= kus_ucusu_km(alis.enlem, alis.boylam, y.enlem, y.boylam) <= ayarlar.en_fazla_km]
    varis = r.choice(adaylar)

    alisa = rota_bul(arac, (alis.enlem, alis.boylam), simdi, rota_ayarlari, ucret_ayarlari)
    yolculuk = rota_bul((alis.enlem, alis.boylam), (varis.enlem, varis.boylam),
                        ileri(simdi, alisa.sure_dk), rota_ayarlari, ucret_ayarlari)
    return Teklif(
        yolcu_adi=f"{r.choice(ayarlar.adlar)} {r.choice(ayarlar.soyadlar)}",
        alis=alis,
        varis=varis,
        alisa_rota=alisa,
        yolculuk_rota=yolculuk,
        ucret_kurus=yolculuk.ucret_kurus,
    )
