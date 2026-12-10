// Oyun saati ve takvimi (Backend/zaman.py'nin aynısı).
// Her oyuncunun saati kendine özel: başladığı gün (İstanbul saatiyle) o tarihin 09:00'ı olarak başlar.
// Gerçekte 1 saniye = oyunda 1 dakika (hız 60).

import type { Ayarlar } from "./ayarlar.ts";

export const GUNDEKI_DAKIKA = 24 * 60;
export const AYLAR = [
  "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
  "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık",
];

export interface OyunZamani {
  gun: number; // kaçıncı oyun günü (1'den)
  yil: number;
  ay: number; // 1-12
  ayinGunu: number;
  haftaninGunu: number; // 0 = pazartesi
  saat: number;
  dakika: number;
  toplamDakika: number; // ilk gün 00:00'dan beri geçen oyun dakikası
  ilkTarih: string; // YYYY-MM-DD
}

function tarihEkle(ilkTarih: string, gun: number): Date {
  const [y, a, g] = ilkTarih.split("-").map(Number);
  return new Date(Date.UTC(y, a - 1, g + gun));
}

function kur(ilkTarih: string, toplamDakika: number): OyunZamani {
  const gunIci = ((toplamDakika % GUNDEKI_DAKIKA) + GUNDEKI_DAKIKA) % GUNDEKI_DAKIKA;
  const gun = Math.floor(toplamDakika / GUNDEKI_DAKIKA) + 1;
  const t = tarihEkle(ilkTarih, gun - 1);
  return {
    gun,
    yil: t.getUTCFullYear(),
    ay: t.getUTCMonth() + 1,
    ayinGunu: t.getUTCDate(),
    haftaninGunu: (t.getUTCDay() + 6) % 7,
    saat: Math.floor(gunIci / 60),
    dakika: gunIci % 60,
    toplamDakika,
    ilkTarih,
  };
}

/** Oyuncunun başlangıç anına göre verilen gerçek andaki oyun zamanı. */
export function oyunZamani(baslangic: Date, simdi: Date, a: Ayarlar["zaman"]): OyunZamani {
  if (simdi < baslangic) throw new Error("Şimdiki zaman başlangıçtan önce olamaz.");
  const oyunSaniye = Math.floor(((simdi.getTime() - baslangic.getTime()) * a.hiz) / 1000);
  const toplam = a.baslangic_saati * 60 + Math.floor(oyunSaniye / 60);
  const yerel = new Date(baslangic.getTime() + a.utc_farki_saat * 3600_000);
  const ilkTarih = yerel.toISOString().slice(0, 10);
  return kur(ilkTarih, toplam);
}

/** Oyun anını verilen oyun dakikası kadar ileri alır. */
export function ileri(an: OyunZamani, dakika: number): OyunZamani {
  return kur(an.ilkTarih, an.toplamDakika + Math.round(dakika));
}

/** Oyun dakikasının gerçekte kaç milisaniye sürdüğü. */
export function oyunDakikasiMs(dakika: number, a: Ayarlar["zaman"]): number {
  return (dakika * 60 * 1000) / a.hiz;
}

/** Oyun dakikasının (ilk gün 00:00'dan beri) gerçek anı; oyunZamani'nın tersi. */
export function dakikaAni(baslangic: Date, toplamDakika: number, a: Ayarlar["zaman"]): Date {
  return new Date(baslangic.getTime() + oyunDakikasiMs(toplamDakika - a.baslangic_saati * 60, a));
}

/** "19:00" (oyun dakikasından saat). */
export function saatMetni(toplamDakika: number): string {
  const g = ((Math.round(toplamDakika) % GUNDEKI_DAKIKA) + GUNDEKI_DAKIKA) % GUNDEKI_DAKIKA;
  return `${String(Math.floor(g / 60)).padStart(2, "0")}:${String(g % 60).padStart(2, "0")}`;
}

export function metin(an: OyunZamani): string {
  const s = String(an.saat).padStart(2, "0");
  const d = String(an.dakika).padStart(2, "0");
  return `${an.ayinGunu} ${AYLAR[an.ay - 1]} ${an.yil} · ${s}:${d}`;
}
