"""Oyun saati ve takvimi.

Her oyuncunun saati kendine özel: oyuncu başladığı gün (İstanbul saatiyle),
o tarihin 09:00'ı olarak başlar. Örn. 10 Aralık 2026'da başlayan oyuncu
"10 Aralık 2026 · 09:00" görür.
Gerçekte geçen 1 saniye, oyunda 1 dakikadır (hız = 60); oyunda 1 gün
gerçekte 24 dakika sürer.
Hız, başlangıç saati ve saat dilimi ayardır; ileride panelden değişecek.
"""

from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone

GUNDEKI_DAKIKA = 24 * 60

AYLAR = (
    "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
    "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık",
)


@dataclass(frozen=True)
class ZamanAyarlari:
    hiz: int = 60  # gerçek 1 saniye = oyunda kaç saniye
    baslangic_saati: int = 9  # ilk gün kaçta başlar
    utc_farki_saat: int = 3  # Türkiye: UTC+3 (yaz saati uygulaması yok)


@dataclass(frozen=True)
class OyunZamani:
    gun: int  # kaçıncı oyun günü (1'den başlar)
    tarih: date  # oyundaki takvim tarihi
    saat: int
    dakika: int
    toplam_dakika: int  # ilk gün 00:00'dan beri geçen oyun dakikası

    def metin(self) -> str:
        ay = AYLAR[self.tarih.month - 1]
        return f"{self.tarih.day} {ay} {self.tarih.year} · {self.saat:02d}:{self.dakika:02d}"


def oyun_zamani(
    baslangic: datetime,
    simdi: datetime,
    ayarlar: ZamanAyarlari = ZamanAyarlari(),
) -> OyunZamani:
    """Oyuncunun başlangıç anına göre şu anki oyun zamanını hesaplar."""
    if baslangic.tzinfo is None or simdi.tzinfo is None:
        raise ValueError("Zamanlar saat dilimi bilgisi içermeli (UTC).")
    if simdi < baslangic:
        raise ValueError("Şimdiki zaman başlangıçtan önce olamaz.")

    gecen_mikro = (simdi - baslangic) // timedelta(microseconds=1)
    oyun_saniye = gecen_mikro * ayarlar.hiz // 1_000_000
    toplam_dakika = ayarlar.baslangic_saati * 60 + oyun_saniye // 60

    gun_ici = toplam_dakika % GUNDEKI_DAKIKA
    gun = toplam_dakika // GUNDEKI_DAKIKA + 1
    yerel = timezone(timedelta(hours=ayarlar.utc_farki_saat))
    ilk_tarih = baslangic.astimezone(yerel).date()
    return OyunZamani(
        gun=gun,
        tarih=ilk_tarih + timedelta(days=gun - 1),
        saat=gun_ici // 60,
        dakika=gun_ici % 60,
        toplam_dakika=toplam_dakika,
    )


def ileri(an: OyunZamani, dakika: float) -> OyunZamani:
    """Oyun anını verilen oyun dakikası kadar ileri alır (yolculuk süresi gibi)."""
    toplam = an.toplam_dakika + int(round(dakika))
    ilk_tarih = an.tarih - timedelta(days=an.gun - 1)
    gun_ici = toplam % GUNDEKI_DAKIKA
    gun = toplam // GUNDEKI_DAKIKA + 1
    return OyunZamani(
        gun=gun,
        tarih=ilk_tarih + timedelta(days=gun - 1),
        saat=gun_ici // 60,
        dakika=gun_ici % 60,
        toplam_dakika=toplam,
    )
