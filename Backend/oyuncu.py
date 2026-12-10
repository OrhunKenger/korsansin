"""Oyuncu modeli.

Kurallar:
- Para kuruş cinsinden tam sayı tutulur (71,94 TL = 7194). Küsuratta hata olmaz.
- Oyun içindeki bütün anlar "oyun dakikası" ile tutulur
  (zaman.OyunZamani.toplam_dakika). Sadece başlangıç anı gerçek zamandır.
- Araba, durak ve şoförler oyuncunun içinde değil, ayrı kayıtlardır.
"""

from datetime import datetime
from enum import Enum
from uuid import UUID, uuid4

from pydantic import BaseModel, Field


class BelgeTuru(str, Enum):
    PSIKOTEKNIK = "psikoteknik"
    SAGLIK_RAPORU = "saglik_raporu"
    SOFOR_KARTI = "sofor_karti"


class Belge(BaseModel):
    tur: BelgeTuru
    alinma_dakikasi: int  # oyun dakikası


class YakalanmaTuru(str, Enum):
    KORSAN = "korsan"
    EHLIYETSIZ = "ehliyetsiz"


class Yakalanma(BaseModel):
    tur: YakalanmaTuru
    dakika: int  # oyun dakikası
    ceza_kurus: int


class SagDurumu(str, Enum):
    YOK = "yok"
    BASVURDU = "basvurdu"
    ONAYLI = "onayli"
    REDDEDILDI = "reddedildi"
    KAPATILDI = "kapatildi"


class SagHesabi(BaseModel):
    durum: SagDurumu = SagDurumu.YOK
    puan: float | None = None  # ilk yolculuktan önce puan yok
    paket_bitis_dakikasi: int | None = None  # oyun dakikası


class Ehliyet(BaseModel):
    var: bool = True
    el_konma_bitis_dakikasi: int | None = None  # oyun dakikası; None = el konmamış


class Oyuncu(BaseModel):
    id: UUID = Field(default_factory=uuid4)
    kullanici_adi: str = Field(min_length=3, max_length=20)
    avatar: str | None = None
    memleket_plaka: int = Field(ge=1, le=81)  # il plaka kodu, 34 = İstanbul
    baslangic: datetime  # gerçek zaman (UTC): 1. Gün 09:00 bu an

    para_kurus: int = 0
    elmas: int = Field(default=0, ge=0)
    onur: int = Field(default=0, ge=-100, le=100)  # -100 sol uç, 0 orta, +100 sağ uç

    ehliyet: Ehliyet = Field(default_factory=Ehliyet)
    sabika: list[Yakalanma] = Field(default_factory=list)
    belgeler: list[Belge] = Field(default_factory=list)
    sag: SagHesabi = Field(default_factory=SagHesabi)

    gorulen_ipuclari: set[str] = Field(default_factory=set)  # dayının gösterdikleri
    bildirim_tercihleri: dict[str, bool] = Field(default_factory=dict)
