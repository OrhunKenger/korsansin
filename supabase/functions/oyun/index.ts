// Korsansın oyun sunucusu. Telefon sadece ekranı gösterir; bütün kurallar burada.
//
// İstek: POST { islem: "durum" | "kabul" | "ret" | "yolcuyu_al" | "parayi_al" }
// Yanıt: oyuncunun güncel durumu (oyun saati, para, araba, aktif yolculuk).
//
// Zaman: gerçek 1 saniye = oyunda 1 dakika (ayar). Sunucu her geçişte zamanı doğrular:
// araba varmadan "Yolcuyu Al", yolculuk bitmeden "Parayı Al" kabul edilmez.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { type Ayarlar, ayarlariKur } from "./ayarlar.ts";
import { teklifUret } from "./teklif.ts";
import { AKTIF, gecis, GecersizGecis, type Kayit } from "./yolculuk.ts";
import { metin, oyunDakikasiMs, oyunZamani } from "./zaman.ts";

const db: SupabaseClient = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

// Ağ gecikmesi için küçük pay: araba varışından en fazla bu kadar önce basılan tuş kabul edilir.
const TOLERANS_MS = 1500;

let ayarOnbellek: { ayar: Ayarlar; an: number } | null = null;
async function ayarlar(): Promise<Ayarlar> {
  if (!ayarOnbellek || Date.now() - ayarOnbellek.an > 60_000) {
    const { data } = await db.from("ayarlar").select("deger").eq("id", 1).maybeSingle();
    ayarOnbellek = { ayar: ayarlariKur(data?.deger ?? {}), an: Date.now() };
  }
  return ayarOnbellek.ayar;
}

interface Oyuncu {
  id: string;
  baslangic: string;
  para_kurus: number;
  arac_enlem: number;
  arac_boylam: number;
  sonraki_teklif_an: string;
}

// deno-lint-ignore no-explicit-any
type Yolculuk = Record<string, any> & { id: string; durum: string; gecmis: Kayit[] };

class OyunHatasi extends Error {}

function beklemeMs(ayar: Ayarlar): number {
  const a = ayar.teklif;
  const dk = a.en_az_bekleme_dk + Math.random() * (a.en_fazla_bekleme_dk - a.en_az_bekleme_dk);
  return oyunDakikasiMs(dk, ayar.zaman);
}

async function oyuncuGetir(id: string, ayar: Ayarlar, simdi: Date): Promise<Oyuncu> {
  const { data } = await db.from("oyuncular").select("*").eq("id", id).maybeSingle();
  if (data) return data as Oyuncu;
  const yeni = {
    id,
    baslangic: simdi.toISOString(), // oyun saati bu istekteki "şimdi"den başlar
    sonraki_teklif_an: simdi.toISOString(), // ilk yolcu hemen gelir
    para_kurus: ayar.oyuncu.baslangic_parasi_kurus,
    arac_enlem: ayar.oyuncu.arac_baslangic.enlem,
    arac_boylam: ayar.oyuncu.arac_baslangic.boylam,
  };
  const { data: eklenen, error } = await db.from("oyuncular").upsert(yeni, { onConflict: "id" })
    .select("*").single();
  if (error) throw error;
  return eklenen as Oyuncu;
}

async function aktifYolculuk(oyuncuId: string): Promise<Yolculuk | null> {
  const { data, error } = await db.from("yolculuklar").select("*")
    .eq("oyuncu_id", oyuncuId).in("durum", AKTIF).maybeSingle();
  if (error) throw error;
  return data as Yolculuk | null;
}

/** Yolculuğu yalnızca beklenen durumdaysa günceller (çift dokunmaya karşı). */
async function yolculukGuncelle(y: Yolculuk, beklenen: string, degisiklik: Record<string, unknown>) {
  const { data, error } = await db.from("yolculuklar").update(degisiklik)
    .eq("id", y.id).eq("durum", beklenen).select("*").maybeSingle();
  if (error) throw error;
  if (!data) throw new OyunHatasi("Yolculuk bu arada değişti.");
  return data as Yolculuk;
}

async function oyuncuGuncelle(id: string, degisiklik: Partial<Oyuncu>): Promise<Oyuncu> {
  const { data, error } = await db.from("oyuncular").update(degisiklik).eq("id", id).select("*").single();
  if (error) throw error;
  return data as Oyuncu;
}

function yanit(oyuncu: Oyuncu, yolculuk: Yolculuk | null, simdi: Date, ayar: Ayarlar) {
  const z = oyunZamani(new Date(oyuncu.baslangic), simdi, ayar.zaman);
  return {
    sunucu_an: simdi.toISOString(),
    zaman: { toplam_dakika: z.toplamDakika, ilk_tarih: z.ilkTarih, hiz: ayar.zaman.hiz, metin: metin(z) },
    para_kurus: oyuncu.para_kurus,
    arac: { enlem: oyuncu.arac_enlem, boylam: oyuncu.arac_boylam },
    sonraki_teklif_an: oyuncu.sonraki_teklif_an,
    yolculuk: yolculuk && {
      id: yolculuk.id,
      durum: yolculuk.durum,
      yolcu_adi: yolculuk.yolcu_adi,
      alis: yolculuk.alis,
      varis: yolculuk.varis,
      alisa_rota: yolculuk.alisa_rota,
      yolculuk_rota: yolculuk.yolculuk_rota,
      ucret_kurus: yolculuk.ucret_kurus,
      teklif_bitis: yolculuk.teklif_bitis,
      kabul_an: yolculuk.kabul_an,
      alis_an: yolculuk.alis_an,
    },
  };
}

/** Haritadaki trafik katmanı: oyuncunun şu anki oyun saatinde bütün karelerin yoğunluğu. */
async function trafik(oyuncu: Oyuncu, simdi: Date, ayar: Ayarlar) {
  const z = oyunZamani(new Date(oyuncu.baslangic), simdi, ayar.zaman);
  const mevsim = ayar.rota.kis_aylari.includes(z.ay) ? "kis" : "yaz";
  const { data, error } = await db.rpc("trafik_saat", { mevsim_: mevsim, gun_: z.haftaninGunu, saat_: z.saat });
  if (error) throw error;
  return { anahtar: `${mevsim}|${z.haftaninGunu}|${z.saat}`, kareler: data ?? {} };
}

async function isle(kullaniciId: string, islem: string) {
  const ayar = await ayarlar();
  const simdi = new Date();
  let oyuncu = await oyuncuGetir(kullaniciId, ayar, simdi);
  if (islem === "trafik") return await trafik(oyuncu, simdi, ayar);
  let y = await aktifYolculuk(oyuncu.id);

  // Cevaplanmayan teklif düşer, yeni bekleme başlar.
  if (y && y.durum === "teklif" && simdi > new Date(y.teklif_bitis)) {
    const g = gecis(y.durum, y.gecmis, ["sure_doldu"], simdi);
    await yolculukGuncelle(y, "teklif", g);
    oyuncu = await oyuncuGuncelle(oyuncu.id, {
      sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
    });
    y = null;
  }

  switch (islem) {
    case "durum": {
      if (!y && simdi >= new Date(oyuncu.sonraki_teklif_an)) {
        try {
          const z = oyunZamani(new Date(oyuncu.baslangic), simdi, ayar.zaman);
          const t = await teklifUret(db, [oyuncu.arac_enlem, oyuncu.arac_boylam], z, ayar);
          const { data, error } = await db.from("yolculuklar").insert({
            oyuncu_id: oyuncu.id,
            durum: "teklif",
            ...t,
            teklif_an: simdi.toISOString(),
            teklif_bitis: new Date(simdi.getTime() + ayar.teklif.cevap_suresi_sn * 1000).toISOString(),
            gecmis: [{ durum: "teklif", an: simdi.toISOString() }],
          }).select("*").single();
          // Aynı anda gelen iki istek: tek aktif yolculuk kuralı ikincisini reddeder.
          y = error ? await aktifYolculuk(oyuncu.id) : (data as Yolculuk);
        } catch (e) {
          console.error("teklif üretilemedi", e);
          oyuncu = await oyuncuGuncelle(oyuncu.id, {
            sonraki_teklif_an: new Date(simdi.getTime() + 5000).toISOString(),
          });
        }
      }
      break;
    }
    case "kabul": {
      if (!y || y.durum !== "teklif") throw new OyunHatasi("Kabul edilecek teklif yok.");
      y = await yolculukGuncelle(y, "teklif", {
        ...gecis(y.durum, y.gecmis, ["yolcuya_gidiliyor"], simdi),
        kabul_an: simdi.toISOString(),
      });
      break;
    }
    case "ret": {
      if (!y || y.durum !== "teklif") throw new OyunHatasi("Reddedilecek teklif yok.");
      await yolculukGuncelle(y, "teklif", gecis(y.durum, y.gecmis, ["reddedildi"], simdi));
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
      });
      y = null;
      break;
    }
    case "yolcuyu_al": {
      if (!y || y.durum !== "yolcuya_gidiliyor") throw new OyunHatasi("Alınacak yolcu yok.");
      const varis = new Date(y.kabul_an).getTime() + oyunDakikasiMs(y.alisa_rota.sure_dk, ayar.zaman);
      if (simdi.getTime() + TOLERANS_MS < varis) throw new OyunHatasi("Araba henüz yolcuya varmadı.");
      y = await yolculukGuncelle(y, "yolcuya_gidiliyor", {
        ...gecis(y.durum, y.gecmis, ["yolcu_arabada", "goturuluyor"], simdi),
        alis_an: simdi.toISOString(),
      });
      oyuncu = await oyuncuGuncelle(oyuncu.id, { arac_enlem: y.alis.enlem, arac_boylam: y.alis.boylam });
      break;
    }
    case "parayi_al": {
      if (!y || y.durum !== "goturuluyor") throw new OyunHatasi("Bitmiş yolculuk yok.");
      const varis = new Date(y.alis_an).getTime() + oyunDakikasiMs(y.yolculuk_rota.sure_dk, ayar.zaman);
      if (simdi.getTime() + TOLERANS_MS < varis) throw new OyunHatasi("Yolculuk henüz bitmedi.");
      const ucret = y.ucret_kurus as number;
      await yolculukGuncelle(y, "goturuluyor", {
        ...gecis(y.durum, y.gecmis, ["varildi", "odendi"], simdi),
        odeme_an: simdi.toISOString(),
      });
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        para_kurus: oyuncu.para_kurus + ucret,
        arac_enlem: y.varis.enlem,
        arac_boylam: y.varis.boylam,
        sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
      });
      y = null;
      break;
    }
    default:
      throw new OyunHatasi(`Bilinmeyen işlem: ${islem}`);
  }
  return yanit(oyuncu, y, simdi, ayar);
}

function json(veri: unknown, durum = 200) {
  return new Response(JSON.stringify(veri), {
    status: durum,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

Deno.serve(async (istek) => {
  try {
    const jwt = (istek.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: kullanici, error } = await db.auth.getUser(jwt);
    if (error || !kullanici?.user) return json({ hata: "Giriş gerekli." }, 401);
    const govde = await istek.json().catch(() => ({}));
    return json(await isle(kullanici.user.id, String(govde.islem ?? "durum")));
  } catch (e) {
    if (e instanceof OyunHatasi || e instanceof GecersizGecis) return json({ hata: e.message }, 409);
    console.error(e);
    // deno-lint-ignore no-explicit-any
    const ayrinti = e instanceof Error ? e.message : (e as any)?.message ?? JSON.stringify(e);
    return json({ hata: "Sunucu hatası.", ayrinti }, 500);
  }
});
