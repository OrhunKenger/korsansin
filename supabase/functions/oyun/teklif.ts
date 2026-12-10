// Yolcu teklifi: arabaya yakın bir yerden, başka bir yere giden yolcu (Backend/teklif.py'nin aynısı).
// İlk sürüm: yolcunun sadece adı var; özellikler, bahşiş ve kaçma sonra.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import { korsanUcreti, type Nokta, type Rota, rotaBul } from "./rota.ts";
import { ileri, type OyunZamani } from "./zaman.ts";

export interface Yer {
  ad: string;
  tur: string;
  enlem: number;
  boylam: number;
}

export interface Teklif {
  yolcu_adi: string;
  alis: Yer;
  varis: Yer;
  alisa_rota: Rota;
  yolculuk_rota: Rota;
  ucret_kurus: number;
  acil: boolean; // acil hasta: hastaneye gider, ücretin bir kısmını öder, onur kazandırır
}

export function kusUcusuKm(e1: number, b1: number, e2: number, b2: number): number {
  const r = 6371, rad = Math.PI / 180;
  const de = (e2 - e1) * rad, db = (b2 - b1) * rad;
  const x = Math.sin(de / 2) ** 2 + Math.cos(e1 * rad) * Math.cos(e2 * rad) * Math.sin(db / 2) ** 2;
  return 2 * r * Math.asin(Math.sqrt(x));
}

let onbellek: Yer[] | null = null;

async function yerler(db: SupabaseClient, a: Ayarlar["teklif"]): Promise<Yer[]> {
  if (!onbellek) {
    const { data, error } = await db.from("yerler").select("ad, tur, enlem, boylam").limit(10_000);
    if (error) throw error;
    onbellek = data as Yer[];
  }
  return onbellek.filter((y) => a.yolculuk_turleri.includes(y.tur));
}

const sec = <T>(dizi: T[]): T => dizi[Math.floor(Math.random() * dizi.length)];

/** arac: arabanın konumu. simdi: teklifin geldiği oyun anı. egri: arabanın tüketim eğrisi. */
export async function teklifUret(
  db: SupabaseClient, arac: Nokta, simdi: OyunZamani, ayar: Ayarlar, egri: [number, number][],
): Promise<Teklif> {
  const a = ayar.teklif;
  const hepsi = await yerler(db, a);
  const yakinlar = [...hepsi].sort((x, y) =>
    kusUcusuKm(arac[0], arac[1], x.enlem, x.boylam) - kusUcusuKm(arac[0], arac[1], y.enlem, y.boylam)
  );
  const alis = sec(yakinlar.slice(0, a.yakin_yer_sayisi));
  const adaylar = hepsi.filter((y) => {
    const km = kusUcusuKm(alis.enlem, alis.boylam, y.enlem, y.boylam);
    return km >= a.en_az_km && km <= a.en_fazla_km;
  });
  // Ara sıra acil hasta: en yakın birkaç hastaneden birine.
  const hastaneler = alis.tur === "hastane" ? [] : adaylar.filter((y) => y.tur === "hastane")
    .sort((x, y) => kusUcusuKm(alis.enlem, alis.boylam, x.enlem, x.boylam) - kusUcusuKm(alis.enlem, alis.boylam, y.enlem, y.boylam))
    .slice(0, 3);
  const acil = hastaneler.length > 0 && Math.random() < a.acil.ihtimal;
  const varis = acil ? sec(hastaneler) : sec(adaylar);

  const alisa = await rotaBul(db, arac, [alis.enlem, alis.boylam], simdi, ayar, egri);
  const yolculuk = await rotaBul(
    db, [alis.enlem, alis.boylam], [varis.enlem, varis.boylam], ileri(simdi, alisa.sure_dk), ayar, egri,
  );
  return {
    yolcu_adi: `${sec(a.adlar)} ${sec(a.soyadlar)}`,
    alis,
    varis,
    alisa_rota: alisa,
    yolculuk_rota: yolculuk,
    ucret_kurus: Math.round(korsanUcreti(yolculuk.mesafe_m, ayar.ucret) * (acil ? a.acil.ucret_carpani : 1)),
    acil,
  };
}

/** Çapraz sorguda yanlış seçenek olacak yer adları (yolculuk yerlerinden rastgele). */
export async function rastgeleYerAdlari(db: SupabaseClient, ayar: Ayarlar, sayi: number): Promise<string[]> {
  const hepsi = await yerler(db, ayar.teklif);
  return Array.from({ length: sayi * 2 }, () => sec(hepsi).ad).slice(0, sayi * 2);
}
