// Rent a car: firmalar, şubeler, araba kataloğu, şube filoları ve fiyatlar.
//
// - Firmalar/şubeler/katalog veritabanından bir kere okunur (fonksiyon örneği boyunca önbellekte).
// - Şubenin o günkü arabaları (ilanlar) şube ve oyun günü tohumundan üretilir: stok tablosu yok,
//   herkes kendi oyun gününde aynı ilanları görür; oyuncunun kiraladığı ilan ona bir daha çıkmaz.
// - Fiyat: arabanın piyasa değeri × kira oranı × firma çarpanı. Uygulama fiyatı esas; şubede
//   (yerinde) fiyat ilan başına değişken bir farkla: bazen ucuz, bazen pahalı (ayar).

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import { kusUcusuKm } from "./teklif.ts";

export interface Firma {
  id: number;
  ad: string;
  buyuk: boolean;
  renk: string;
  fiyat_carpani: number;
  korsana_goz_yumar: boolean;
  pay_orani: number;
  turler: string[];
  yas_araligi: [number, number];
  filo_araligi: [number, number];
}

export interface Sube {
  id: number;
  firma_id: number;
  ilce: string;
  enlem: number;
  boylam: number;
}

export interface Model {
  id: number;
  ad: string;
  kategori: string;
  sinif: "ekonomi" | "orta" | "luks";
  yakit: string;
  hibrit: boolean;
  depo: number;
  karma: number;
  konfor: number;
  dayaniklilik: number;
  ilk_yil: number;
  son_yil: number;
  genel_kurus: number;
  p05_kurus: number | null;
  p615_kurus: number | null;
}

export interface Ilan {
  no: number;
  model_id: number;
  yil: number;
  km: number;
  tur: "sabit" | "pay";
  deger_kurus: number;
  uygulama_gunluk_kurus: number; // indirimsiz gün başı (pay türünde 0)
  yerinde_gunluk_kurus: number;
  pay_orani: number; // pay türünde firmanın payı; sabitte 0
  renk: string; // boya rengi (ayar: kiralama.renkler)
}

interface Veri {
  firmalar: Map<number, Firma>;
  subeler: Map<number, Sube>;
  modeller: Map<number, Model>;
}

let onbellek: Veri | null = null;

export async function veri(db: SupabaseClient): Promise<Veri> {
  if (!onbellek) {
    const [f, s, m] = await Promise.all([
      db.from("rentacar_firmalari").select("*"),
      db.from("rentacar_subeleri").select("*"),
      db.from("arac_modelleri").select("*"),
    ]);
    for (const r of [f, s, m]) if (r.error) throw r.error;
    onbellek = {
      firmalar: new Map((f.data as Firma[]).map((x) => [x.id, x])),
      subeler: new Map((s.data as Sube[]).map((x) => [x.id, x])),
      modeller: new Map((m.data as Model[]).map((x) => [x.id, x])),
    };
  }
  return onbellek;
}

// MARK: Tohumlu rastgele

export function karistir(...sayilar: number[]): number {
  let h = 2166136261;
  for (const n of sayilar) {
    h ^= n | 0;
    h = Math.imul(h, 16777619);
    h ^= h >>> 13;
  }
  return h >>> 0;
}

export function rastgele(tohum: number): () => number {
  let a = tohum;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export const aralik = (r: () => number, en_az: number, en_cok: number) => en_az + r() * (en_cok - en_az);
export const tamAralik = (r: () => number, en_az: number, en_cok: number) => Math.floor(aralik(r, en_az, en_cok + 1));

// MARK: Değer ve fiyat

/** Arabanın piyasa değeri (kuruş): katalogdaki piyasa fiyatlarından yaşa ve kilometreye göre. */
export function deger(m: Model, yas: number, km: number, ayar: Ayarlar): number {
  const k = ayar.kiralama;
  const veriYili = k.veri_yili;
  let oran = k.yillik_dusus[m.sinif];
  let refYas: number, refKurus: number;
  if (m.p05_kurus && m.p615_kurus) {
    // 0-5 yaş ortası ~2,5; 6-15 yaş ortası ~10: aradaki fark modelin kendi düşüş hızını verir.
    oran = Math.min(0.995, Math.max(0.85, (m.p615_kurus / m.p05_kurus) ** (1 / 7.5)));
    refYas = 2.5;
    refKurus = m.p05_kurus;
  } else if (m.p615_kurus) {
    refYas = 10.5;
    refKurus = m.p615_kurus;
  } else {
    // Genel ortalama: uzun süredir satılan modellerde ilanların çoğu eski arabalar; 0-5/6-15 yaş
    // verisi olan modellerde genel ortalama ~10 yaşındaki arabanın fiyatına denk çıkıyor
    // (ör. Clio genel 828 bin, 6-15 yaş 850 bin). Yeni modellerde üretim yıllarının ortası.
    const omur = veriYili - m.ilk_yil;
    refYas = omur >= 10 ? 10 : Math.max(1, veriYili - (m.ilk_yil + m.son_yil) / 2);
    refKurus = m.genel_kurus;
  }
  let v = refKurus * oran ** (Math.max(0, yas) - refYas);
  const beklenenKm = Math.max(5_000, yas * k.yillik_km);
  const kmCarpani = 1 - 0.15 * ((km - beklenenKm) / Math.max(beklenenKm, 20_000));
  v *= Math.min(1.1, Math.max(0.8, kmCarpani));
  return Math.round(v);
}

const onaYuvarla = (kurus: number) => Math.max(10_00, Math.round(kurus / 10_00) * 10_00);

/** Süre indirimi: 1-2 gün yok, 3-6 %5, 7-29 %10, 30+ %25 (ayar). */
export function indirim(gun: number, ayar: Ayarlar): number {
  let oran = 0;
  for (const [enAzGun, o] of ayar.kiralama.indirimler) if (gun >= enAzGun) oran = o;
  return oran;
}

/** Kiralamanın toplam tutarı (sabit tür). */
export function toplamTutar(gunluk: number, gun: number, ayar: Ayarlar): number {
  return Math.round(gunluk * gun * (1 - indirim(gun, ayar)) / 100) * 100;
}

/** Şubenin verilen oyun günündeki ilanları. */
export function filo(f: Firma, s: Sube, gun: number, oyunYili: number, v: Veri, ayar: Ayarlar): Ilan[] {
  const k = ayar.kiralama;
  const r = rastgele(karistir(s.id, gun, 7919));
  // Renk ayrı tohumdan: renk eklemek filonun geri kalanını değiştirmesin.
  const rr = rastgele(karistir(s.id, gun, 104729));
  const renkToplam = k.renkler.reduce((t, [, a]) => t + a, 0);
  const agirlik = f.buyuk ? k.sinif_agirligi.buyuk : k.sinif_agirligi.kucuk;
  const modeller = [...v.modeller.values()];
  const sayi = tamAralik(r, f.filo_araligi[0], f.filo_araligi[1]);
  const ilanlar: Ilan[] = [];
  for (let no = 0; no < sayi; no++) {
    const yas = tamAralik(r, f.yas_araligi[0], f.yas_araligi[1]);
    const yil = oyunYili - yas;
    const adaylar = modeller.filter((m) => m.ilk_yil <= yil && yil <= m.son_yil);
    const toplam = adaylar.reduce((t, m) => t + agirlik[m.sinif], 0);
    if (!adaylar.length || toplam <= 0) continue;
    let secim = r() * toplam;
    const m = adaylar.find((x) => (secim -= agirlik[x.sinif]) < 0) ?? adaylar[adaylar.length - 1];
    const yillikKm = f.buyuk ? k.yillik_km : k.yillik_km * 1.4; // küçük firmaların arabaları daha çok yol yapmış
    const km = Math.round((yas * yillikKm * aralik(r, 0.7, 1.3) + aralik(r, 300, 9_000)) / 100) * 100;
    const tur = f.turler[Math.floor(r() * f.turler.length)] as "sabit" | "pay";
    const d = deger(m, yas, km, ayar);
    const fark = aralik(r, k.yerinde_fark.en_az, k.yerinde_fark.en_cok);
    const uygulama = tur === "sabit" ? onaYuvarla(d * k.kira_orani * f.fiyat_carpani) : 0;
    ilanlar.push({
      no,
      model_id: m.id,
      yil,
      km,
      tur,
      deger_kurus: d,
      uygulama_gunluk_kurus: uygulama,
      yerinde_gunluk_kurus: tur === "sabit" ? onaYuvarla(uygulama * (1 - fark)) : 0,
      pay_orani: tur === "pay" ? f.pay_orani : 0,
      renk: renkSec(rr() * renkToplam, k.renkler),
    });
  }
  return ilanlar;
}

function renkSec(secim: number, renkler: [string, number][]): string {
  for (const [ad, a] of renkler) if ((secim -= a) < 0) return ad;
  return renkler[renkler.length - 1][0];
}

/** Arabanın hıza göre tüketim eğrisi: Egeo eğrisi modelin karma tüketimine oranlanır. */
export function tuketimEgrisi(m: Model, ayar: Ayarlar): [number, number][] {
  const c = m.karma / ayar.tuketim.taban_karma;
  return ayar.tuketim.egri.map(([h, l]) => [h, Math.round(l * c * 100) / 100]);
}

export function mesafeM(e1: number, b1: number, e2: number, b2: number): number {
  return kusUcusuKm(e1, b1, e2, b2) * 1000;
}

/** Konuma en yakın şubeler (kuş uçuşu). */
export function yakinSubeler(v: Veri, enlem: number, boylam: number, sayi: number) {
  return [...v.subeler.values()]
    .map((s) => ({ s, m: mesafeM(enlem, boylam, s.enlem, s.boylam) }))
    .sort((a, b) => a.m - b.m)
    .slice(0, sayi);
}

/** Şube ve firmasının telefona giden hali. */
export function subeOzeti(v: Veri, s: Sube, mesafe?: number) {
  const f = v.firmalar.get(s.firma_id)!;
  return {
    id: s.id,
    ilce: s.ilce,
    enlem: s.enlem,
    boylam: s.boylam,
    mesafe_m: mesafe === undefined ? null : Math.round(mesafe),
    firma: { id: f.id, ad: f.ad, renk: f.renk, buyuk: f.buyuk, turler: f.turler },
  };
}

/** Modelin telefona giden hali. */
export function modelOzeti(m: Model) {
  return {
    id: m.id,
    ad: m.ad,
    sinif: m.sinif,
    yakit: m.yakit,
    hibrit: m.hibrit,
    depo: m.depo,
    karma: m.karma,
    konfor: m.konfor,
    dayaniklilik: m.dayaniklilik,
  };
}
