// Bildirimler: ekranın üstünden kayan bant. Her biri bir kere gösterilir, telefon görünce bildirir.
//   tur: mesaj (durak sahibi) | polis | onur | rentacar | ehliyet | cevirme_sonuc

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export interface YeniBildirim {
  tur: string;
  gonderen: string;
  metin: string;
  veri?: Record<string, unknown>;
  an: Date; // oyuncunun sanal şimdisi (2x hızlandırma yüzünden gerçek saat kullanılmaz)
}

export async function bildirimEkle(db: SupabaseClient, oyuncuId: string, b: YeniBildirim) {
  const { error } = await db.from("bildirimler").insert({
    oyuncu_id: oyuncuId,
    tur: b.tur,
    gonderen: b.gonderen,
    metin: b.metin,
    veri: b.veri ?? null,
    an: b.an.toISOString(),
  });
  if (error) throw error;
}

/** Görülmemiş bildirimler, eskiden yeniye (telefon sırayla gösterir). */
export async function gorulmemisler(db: SupabaseClient, oyuncuId: string) {
  const { data, error } = await db.from("bildirimler").select("id, an, tur, gonderen, metin, veri")
    .eq("oyuncu_id", oyuncuId).eq("goruldu", false).order("id", { ascending: true }).limit(20);
  if (error) throw error;
  return data ?? [];
}

export async function goruldu(db: SupabaseClient, oyuncuId: string, idler: number[]) {
  if (!idler.length) return;
  const { error } = await db.from("bildirimler").update({ goruldu: true })
    .eq("oyuncu_id", oyuncuId).in("id", idler);
  if (error) throw error;
}
