"""Yolculuk döngüsü: durumlar ve aralarındaki geçişler.

Ana akış (ekrandaki tek tuşla aynı):
  TEKLIF --Kabul Et--> YOLCUYA_GIDILIYOR --Yolcuyu Al--> YOLCU_ARABADA
  --Götür--> GOTURULUYOR --(varış)--> VARILDI --Parayı Al--> ODENDI

Yan yollar:
  TEKLIF -> REDDEDILDI (oyuncu reddetti) | SURE_DOLDU (cevap vermedi)
  YOLCUYA_GIDILIYOR -> IPTAL (yolcu iptal etti)
  VARILDI -> KACTI (yolcu ödemeden kaçtı)

Fiyat burada yok; ayrı konuşulacak. Anlar oyun dakikası ile tutulur.
"""

from enum import Enum
from uuid import UUID, uuid4

from pydantic import BaseModel, Field


class YolculukKaynagi(str, Enum):
    KORSAN_DURAK = "korsan_durak"
    SAG = "sag"
    TAKSI = "taksi"


class YolculukDurumu(str, Enum):
    TEKLIF = "teklif"
    YOLCUYA_GIDILIYOR = "yolcuya_gidiliyor"
    YOLCU_ARABADA = "yolcu_arabada"
    GOTURULUYOR = "goturuluyor"
    VARILDI = "varildi"
    ODENDI = "odendi"
    REDDEDILDI = "reddedildi"
    SURE_DOLDU = "sure_doldu"
    IPTAL = "iptal"
    KACTI = "kacti"


D = YolculukDurumu

GECISLER: dict[YolculukDurumu, set[YolculukDurumu]] = {
    D.TEKLIF: {D.YOLCUYA_GIDILIYOR, D.REDDEDILDI, D.SURE_DOLDU},
    D.YOLCUYA_GIDILIYOR: {D.YOLCU_ARABADA, D.IPTAL},
    D.YOLCU_ARABADA: {D.GOTURULUYOR},
    D.GOTURULUYOR: {D.VARILDI},
    D.VARILDI: {D.ODENDI, D.KACTI},
    D.ODENDI: set(),
    D.REDDEDILDI: set(),
    D.SURE_DOLDU: set(),
    D.IPTAL: set(),
    D.KACTI: set(),
}


class GecersizGecis(ValueError):
    pass


class DurumKaydi(BaseModel):
    durum: YolculukDurumu
    dakika: int  # oyun dakikası


class Yolculuk(BaseModel):
    id: UUID = Field(default_factory=uuid4)
    oyuncu_id: UUID
    kaynak: YolculukKaynagi
    durum: YolculukDurumu = D.TEKLIF
    gecmis: list[DurumKaydi] = Field(default_factory=list)

    @property
    def bitti_mi(self) -> bool:
        return not GECISLER[self.durum]


def gecis(yolculuk: Yolculuk, yeni: YolculukDurumu, dakika: int) -> Yolculuk:
    """Yolculuğu yeni duruma geçirir; izin verilmeyen geçişte hata verir.

    Orijinali değiştirmez, güncellenmiş bir kopya döndürür.
    """
    if yeni not in GECISLER[yolculuk.durum]:
        raise GecersizGecis(f"{yolculuk.durum.value} -> {yeni.value} geçişine izin yok.")
    if yolculuk.gecmis and dakika < yolculuk.gecmis[-1].dakika:
        raise GecersizGecis("Geçiş zamanı bir önceki geçişten önce olamaz.")
    return yolculuk.model_copy(
        update={
            "durum": yeni,
            "gecmis": [*yolculuk.gecmis, DurumKaydi(durum=yeni, dakika=dakika)],
        }
    )
