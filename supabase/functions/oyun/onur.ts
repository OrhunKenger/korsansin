// Onur (13.12): -100..100, 0'dan başlar. Her değişim sebebiyle kaydedilir ve bildirim olur.
// Etkileri: polisin durdurma ihtimali, ŞAG puanı, bazı durakların kabulü.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import { bildirimEkle } from "./bildirim.ts";

export const sinirla = (x: number) => Math.max(-100, Math.min(100, Math.round(x)));

/** Onurun bölgesi: sırası (0 = Belalı … 4 = Mert) ve adı. */
export function bolge(onur: number, ayar: Ayarlar): { no: number; ad: string } {
  const b = ayar.onur.bolgeler;
  let no = 0;
  for (let i = 0; i < b.length; i++) if (onur >= b[i].alt) no = i;
  return { no, ad: b[no].ad };
}

/** Polisin durdurma ihtimaline çarpan: onur yükseldikçe azalır. */
export function polisCarpani(onur: number, ayar: Ayarlar): number {
  return 1 - ayar.onur.polis_etkisi * (onur / 100);
}

/** ŞAG puan ağırlıkları: onur yükseldikçe 5 yıldız artar (diğerlerinden orantılı alınır),
 *  düştükçe 5 yıldız azalır ve en düşük puan artar. */
export function sagAgirliklari(onur: number, ayar: Ayarlar): [number, number][] {
  const a = ayar.sag.puan_agirliklari.map(([p, w]) => [p, w] as [number, number]);
  const k = ayar.onur.sag_etkisi * (onur / 100);
  const enIyi = a.reduce((x, y) => (y[0] > x[0] ? y : x));
  const enKotu = a.reduce((x, y) => (y[0] < x[0] ? y : x));
  const digerleri = a.filter((x) => x !== enIyi);
  const digerToplam = digerleri.reduce((t, [, w]) => t + w, 0);
  if (k >= 0 && digerToplam > 0) {
    const al = Math.min(k, digerToplam);
    for (const d of digerleri) d[1] -= al * d[1] / digerToplam;
    enIyi[1] += al;
  } else if (k < 0) {
    const ver = Math.min(-k, enIyi[1]);
    enIyi[1] -= ver;
    enKotu[1] += ver;
  }
  return a;
}

/** Onuru değiştiren davranışların telefonda görünen adları (değerler ayarlarda: onur.degisim). */
const KURAL_ADLARI: Record<string, string> = {
  acil: "Acil hastayı hastaneye yetiştirmek",
  dogru: "Çevirmede doğruyu söylemek",
  yalan: "Çevirmede yalan söylemek",
  rusvet: "Polise rüşvet vermek",
  kac: "Çevirmeden kaçmak",
};

/** Telefondaki onur özeti: değer, bölge, etkileri (yüzde olarak) ve onuru ne değiştirir. */
export function onurOzeti(onur: number, ayar: Ayarlar) {
  const b = bolge(onur, ayar);
  const toplam = ayar.sag.puan_agirliklari.reduce((t, [, w]) => t + w, 0);
  const beslik = (a: [number, number][]) => (a.find(([p]) => p === 5)?.[1] ?? 0) / Math.max(1, toplam);
  return {
    deger: onur,
    bolge: b.ad,
    bolge_no: b.no,
    bolgeler: ayar.onur.bolgeler,
    etkiler: {
      polis_yuzde: Math.round((polisCarpani(onur, ayar) - 1) * 100),
      sag_bes_yildiz_yuzde: Math.round((beslik(sagAgirliklari(onur, ayar)) - beslik(ayar.sag.puan_agirliklari)) * 100),
    },
    kurallar: Object.entries(ayar.onur.degisim)
      .map(([sebep, degisim]) => ({ sebep, ad: KURAL_ADLARI[sebep] ?? sebep, degisim }))
      .sort((a, b) => b.degisim - a.degisim),
  };
}

/** Onuru değiştirir (sınırlanır), kaydeder ve bildirim üretir. Yeni onuru döner. */
export async function onurDegistir(
  db: SupabaseClient, oyuncuId: string, mevcut: number, sebep: string, metin: string, ayar: Ayarlar, an: Date,
  degisim = ayar.onur.degisim[sebep] ?? 0,
): Promise<number> {
  const yeni = sinirla(mevcut + degisim);
  const fark = yeni - mevcut;
  if (fark === 0) return mevcut;
  const { error } = await db.from("oyuncular").update({ onur: yeni }).eq("id", oyuncuId);
  if (error) throw error;
  const { error: e2 } = await db.from("onur_kayitlari").insert({
    oyuncu_id: oyuncuId, degisim: fark, onur: yeni, sebep, metin, an: an.toISOString(),
  });
  if (e2) throw e2;
  const once = bolge(mevcut, ayar), sonra = bolge(yeni, ayar);
  await bildirimEkle(db, oyuncuId, {
    tur: "onur",
    gonderen: "Onur",
    metin,
    veri: { degisim: fark, onur: yeni, bolge: sonra.ad, bolge_degisti: once.no !== sonra.no },
    an,
  });
  return yeni;
}

/** Onur geçmişi (son kayıtlar). */
export async function onurGecmisi(db: SupabaseClient, oyuncuId: string) {
  const { data, error } = await db.from("onur_kayitlari").select("an, degisim, onur, sebep, metin")
    .eq("oyuncu_id", oyuncuId).order("an", { ascending: false }).limit(60);
  if (error) throw error;
  return data ?? [];
}
