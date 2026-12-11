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

// MARK: Hızlandırma (2x)
// Her oyuncunun "sanal şimdi"si var: gerçek saat + hızlandırmalardan biriken fazladan süre.
// Sunucudaki bütün hesaplar bu sanal ana göre yapılır; hızlandırma açıkken her şey çarpan kadar hızlı akar.

export interface Hizlandirma {
  hiz_baslangic: string | null; // son hızlandırmanın gerçek başlangıcı
  hiz_bitis: string | null; // gerçek bitişi
  hiz_carpan: number;
  hiz_birikim_ms: number | string; // bitmiş hızlandırmalardan biriken fazladan süre (bigint)
}

/** Son hızlandırmanın `gercek` anına kadar eklediği fazladan süre (ms). */
function sonHizEki(h: Hizlandirma, gercek: number): number {
  if (!h.hiz_baslangic || !h.hiz_bitis) return 0;
  const bas = Date.parse(h.hiz_baslangic);
  const son = Math.min(gercek, Date.parse(h.hiz_bitis));
  return son > bas ? (son - bas) * (Number(h.hiz_carpan) - 1) : 0;
}

/** Oyuncunun sanal şimdisi. */
export function sanalSimdi(h: Hizlandirma, gercek: Date): Date {
  return new Date(gercek.getTime() + Number(h.hiz_birikim_ms ?? 0) + sonHizEki(h, gercek.getTime()));
}

/** Hızlandırmanın gerçekte kalan süresi (ms). */
export function hizKalanMs(h: Hizlandirma, gercek: Date): number {
  return h.hiz_bitis ? Math.max(0, Date.parse(h.hiz_bitis) - gercek.getTime()) : 0;
}

/** `jeton` kadar hızlandırma ekler: açıksa süresi uzar, değilse şimdiden başlar. Yazılacak alanları döner. */
export function hizlandirmaEkle(h: Hizlandirma, gercek: Date, jeton: number, a: { carpan: number; jeton_dk: number }) {
  const ek = jeton * a.jeton_dk * 60_000;
  if (hizKalanMs(h, gercek) > 0) {
    return { hiz_bitis: new Date(Date.parse(h.hiz_bitis!) + ek).toISOString() };
  }
  return {
    hiz_birikim_ms: Number(h.hiz_birikim_ms ?? 0) + sonHizEki(h, gercek.getTime()),
    hiz_baslangic: gercek.toISOString(),
    hiz_bitis: new Date(gercek.getTime() + ek).toISOString(),
    hiz_carpan: a.carpan,
  };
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
