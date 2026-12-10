// ŞAG: oyun içi çağırma uygulaması (gerçek Martı TAG gibi: komisyon yok, paket alınır).
// - Başvuru: ad soyad + seçilen araba; ehliyet, ruhsat ve sabıka kaydı gerçeğine yakın alanlarla üretilir.
//   Araba en az ayardaki model yılı olmalı. İnceleme ayardaki oyun süresi kadar sürer, sonra onaylanır.
// - Paket (3 saatlik / günlük / haftalık) alınınca ve "Müsait" açıkken, kayıtlı arabayı sürüyorsan
//   ŞAG yolcusu gelir: korsandan daha sık, km başına ŞAG ücretiyle. Yolculuk sonunda yolcu puan verir.

import type { Ayarlar } from "./ayarlar.ts";
import { type OyunZamani, oyunDakikasiMs } from "./zaman.ts";

export interface SagHesabi {
  oyuncu_id: string;
  durum: "inceleniyor" | "onayli" | "reddedildi";
  kiralama_id: string | null;
  plaka: string | null;
  ad_soyad: string;
  // deno-lint-ignore no-explicit-any
  belgeler: any;
  basvuru_an: string;
  onay_an: string;
  paket_turu: string | null;
  paket_bitis: string | null;
  musait: boolean;
  puan_toplam: number;
  puan_sayisi: number;
}

export class SagHatasi extends Error {}

/** Paketi süren, müsait, onaylı ve kayıtlı arabayı süren oyuncuya ŞAG yolcusu gelir. */
export function sagAktif(h: SagHesabi | null, surulenId: string | null | undefined, simdi: Date): boolean {
  return !!h && h.durum === "onayli" && h.musait && !!h.paket_bitis && new Date(h.paket_bitis) > simdi &&
    !!surulenId && surulenId === h.kiralama_id;
}

export function sagUcreti(mesafeM: number, ayar: Ayarlar): number {
  return Math.max(ayar.sag.en_az_kurus, Math.round((mesafeM / 1000) * ayar.sag.km_kurus));
}

/** Yolcunun verdiği puan: ayardaki ağırlıklarla (çoğunlukla 5). */
/** Yolcunun verdiği puan; ağırlıklar verilmezse ayardaki (onura göre ayarlanmış olanı index.ts verir). */
export function sagPuani(ayar: Ayarlar, agirliklar?: [number, number][]): number {
  const a = agirliklar ?? (ayar.sag.puan_agirliklari as [number, number][]);
  const toplam = a.reduce((t, [, w]) => t + w, 0);
  let r = Math.random() * toplam;
  for (const [p, w] of a) {
    if ((r -= w) <= 0) return p;
  }
  return a[0][0];
}

export function ortalamaPuan(h: SagHesabi): number {
  return h.puan_sayisi > 0 ? Math.round((h.puan_toplam / h.puan_sayisi) * 100) / 100 : 5;
}

/** İnceleme biten başvuru onaylanır (sunucu her istekte bakar). */
export function onaylanmaliMi(h: SagHesabi | null, simdi: Date): boolean {
  return !!h && h.durum === "inceleniyor" && simdi >= new Date(h.onay_an);
}

export function onayAni(simdi: Date, ayar: Ayarlar): Date {
  return new Date(simdi.getTime() + oyunDakikasiMs(ayar.sag.inceleme_dk, ayar.zaman));
}

// MARK: Belgeler

const rakam = (n: number) => Array.from({ length: n }, () => Math.floor(Math.random() * 10)).join("");
const tarih = (d: Date) =>
  `${String(d.getUTCDate()).padStart(2, "0")}.${String(d.getUTCMonth() + 1).padStart(2, "0")}.${d.getUTCFullYear()}`;
const harfler = "ABCDEFGHJKLMNPRSTUVWXYZ0123456789";

/** Geçerli T.C. kimlik numarası (10. ve 11. hane kurala uygun). */
function tcKimlik(): string {
  const d = [1 + Math.floor(Math.random() * 9), ...Array.from({ length: 8 }, () => Math.floor(Math.random() * 10))];
  const tek = d[0] + d[2] + d[4] + d[6] + d[8];
  const cift = d[1] + d[3] + d[5] + d[7];
  d.push(((tek * 7 - cift) % 10 + 10) % 10);
  d.push(d.reduce((t, x) => t + x, 0) % 10);
  return d.join("");
}

const ILCELER = ["KADIKÖY", "ÜSKÜDAR", "FATİH", "BAKIRKÖY", "ŞİŞLİ", "BEŞİKTAŞ", "ESENYURT", "BAĞCILAR", "PENDİK",
  "KARTAL", "ÜMRANİYE", "MALTEPE", "AVCILAR", "SULTANGAZİ", "GAZİOSMANPAŞA", "KÜÇÜKÇEKMECE"];
const sec = <T>(d: T[]): T => d[Math.floor(Math.random() * d.length)];

/** Başvuruda üretilen belgeler; uygulama bunları gerçek belgeler gibi çizer. */
export function belgeleriUret(
  adSoyad: string,
  arac: { plaka: string; model: string; yil: number; renk: string; sahibi: string },
  z: OyunZamani,
) {
  const parca = adSoyad.trim().split(/\s+/);
  const soyadi = (parca.length > 1 ? parca.pop()! : "").toLocaleUpperCase("tr-TR");
  const adi = parca.join(" ").toLocaleUpperCase("tr-TR");
  const bugun = new Date(Date.UTC(z.yil, z.ay - 1, z.ayinGunu));
  const yas = 23 + Math.floor(Math.random() * 25);
  const dogum = new Date(Date.UTC(z.yil - yas, Math.floor(Math.random() * 12), 1 + Math.floor(Math.random() * 28)));
  const verilis = new Date(Date.UTC(z.yil - 1 - Math.floor(Math.random() * 6), Math.floor(Math.random() * 12),
    1 + Math.floor(Math.random() * 28)));
  const gecerlilik = new Date(Date.UTC(verilis.getUTCFullYear() + 10, verilis.getUTCMonth(), verilis.getUTCDate()));
  const ilce = sec(ILCELER);
  const tescil = new Date(Date.UTC(arac.yil, Math.floor(Math.random() * 12), 1 + Math.floor(Math.random() * 28)));
  const [marka, ...tip] = arac.model.split(" ");
  const tc = tcKimlik();
  return {
    ehliyet: {
      soyadi,
      adi,
      dogum: `${tarih(dogum)} İSTANBUL`,
      verilis: tarih(verilis),
      gecerlilik: tarih(gecerlilik),
      veren: `${ilce} NÜFUS MÜD.`,
      tc,
      belge_no: rakam(6),
      siniflar: "B",
    },
    ruhsat: {
      plaka: arac.plaka,
      ilk_tescil: tarih(tescil),
      tescil: tarih(new Date(bugun.getTime() - (30 + Math.floor(Math.random() * 600)) * 86_400_000)),
      marka: marka.toLocaleUpperCase("tr-TR"),
      tip: tip.join(" ").toLocaleUpperCase("tr-TR"),
      model_yili: arac.yil,
      renk: arac.renk.toLocaleUpperCase("tr-TR"),
      sasi: Array.from({ length: 17 }, () => sec([...harfler])).join(""),
      motor: Array.from({ length: 10 }, () => sec([...harfler])).join(""),
      sahibi: arac.sahibi.toLocaleUpperCase("tr-TR"),
      kullanim: "HUSUSİ",
      seri: `${sec(["AA", "AB", "AC", "AD"])} ${rakam(6)}`,
    },
    sabika: {
      ad_soyad: `${adi} ${soyadi}`.trim(),
      tc,
      sonuc: "ADLİ SİCİL KAYDI YOKTUR",
      belge_no: `${rakam(4)}-${rakam(4)}-${rakam(4)}`,
      tarih: tarih(bugun),
      dogrulama: Array.from({ length: 12 }, () => sec([...harfler])).join(""),
    },
  };
}
