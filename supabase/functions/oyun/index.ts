// Korsansın oyun sunucusu. Telefon sadece ekranı gösterir; bütün kurallar burada.
//
// İstek: POST { islem, ...}
//   Yolculuk: durum | kabul | ret | yolcuyu_al | parayi_al | yakit_al | trafik
//   Rent a car: subeler | sube_ilanlari | kirala | uzat | subeye_git | gidisi_birak
// Yanıt: oyuncunun güncel durumu (oyun saati, para, konum, kiralama, şubeye gidiş, aktif yolculuk);
// subeler ve sube_ilanlari kendi listelerini döner.
//
// Zaman: gerçek 1 saniye = oyunda 1 dakika (ayar). Sunucu her geçişte zamanı doğrular:
// araba varmadan "Yolcuyu Al", yolculuk bitmeden "Parayı Al" kabul edilmez.
//
// Araba rent a car'dan kiralanır. Arabasızken ve şubeye giderken yolcu gelmez. Kiralama süresi
// dolunca (yolculuk ya da gidiş bitmişse) araba geri alınır.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { type Ayarlar, ayarlariKur } from "./ayarlar.ts";
import {
  filo, mesafeM, type Model, modelOzeti, subeOzeti, toplamTutar, tuketimEgrisi, veri, yakinSubeler,
} from "./kiralama.ts";
import { type Rota, rotaBul } from "./rota.ts";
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

interface Gidis {
  sube_id: number;
  rota: Rota;
  baslangic_an: string;
}

interface Oyuncu {
  id: string;
  baslangic: string;
  para_kurus: number;
  arac_enlem: number; // oyuncunun (arabası varsa arabanın) konumu
  arac_boylam: number;
  sonraki_teklif_an: string;
  yakit_l: number;
  gidis: Gidis | null;
}

interface Kiralama {
  id: string;
  oyuncu_id: string;
  sube_id: number;
  model_id: number;
  model_yili: number;
  km: number;
  tur: "sabit" | "pay";
  gunluk_kurus: number;
  gunluk_taban_kurus: number;
  pay_orani: number;
  gun: number;
  yerinde: boolean;
  odenen_kurus: number;
  baslangic: string;
  bitis: string;
  durum: string;
  ilan: string | null;
  renk: string | null;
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
  // Yeni oyuncu arabasız, başlangıç konumuna en yakın şubenin önünde başlar.
  const v = await veri(db);
  const b = ayar.oyuncu.baslangic_konum;
  const [ilk] = yakinSubeler(v, b.enlem, b.boylam, 1);
  const yeni = {
    id,
    baslangic: simdi.toISOString(), // oyun saati bu istekteki "şimdi"den başlar
    sonraki_teklif_an: simdi.toISOString(),
    yakit_l: 0,
    para_kurus: ayar.oyuncu.baslangic_parasi_kurus,
    arac_enlem: ilk?.s.enlem ?? b.enlem,
    arac_boylam: ilk?.s.boylam ?? b.boylam,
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

async function aktifKiralama(oyuncuId: string): Promise<Kiralama | null> {
  const { data, error } = await db.from("kiralamalar").select("*")
    .eq("oyuncu_id", oyuncuId).eq("durum", "aktif").maybeSingle();
  if (error) throw error;
  return data as Kiralama | null;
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

async function kiralamayiBitir(k: Kiralama, neden: string) {
  const { error } = await db.from("kiralamalar").update({ durum: "bitti", bitis_nedeni: neden })
    .eq("id", k.id).eq("durum", "aktif");
  if (error) throw error;
}

/** Bekleyen teklifi düşürür (şubeye gidince, araba değişince). */
async function teklifiDusur(y: Yolculuk | null, simdi: Date): Promise<Yolculuk | null> {
  if (y && y.durum === "teklif") {
    await yolculukGuncelle(y, "teklif", gecis(y.durum, y.gecmis, ["reddedildi"], simdi));
    return null;
  }
  return y;
}

/** Gidişin verilen andaki konumu ve o ana kadar yakılan yakıt. */
function gidisAni(g: Gidis, simdi: Date, ayar: Ayarlar) {
  const r = g.rota;
  const gecen = (simdi.getTime() - new Date(g.baslangic_an).getTime()) * ayar.zaman.hiz / 60_000;
  if (gecen >= r.sure_dk) {
    const son = r.noktalar[r.noktalar.length - 1];
    return { bitti: true, enlem: son[0], boylam: son[1], yakit_l: r.yakit_l };
  }
  let t = 0;
  for (let i = 0; i < r.sureler.length; i++) {
    const s = r.sureler[i];
    if (t + s >= gecen && s > 0) {
      const o = (gecen - t) / s;
      const [a, b] = [r.noktalar[i], r.noktalar[i + 1]];
      return {
        bitti: false,
        enlem: a[0] + (b[0] - a[0]) * o,
        boylam: a[1] + (b[1] - a[1]) * o,
        yakit_l: r.yakit_l * Math.max(0, gecen) / Math.max(r.sure_dk, 0.001),
      };
    }
    t += s;
  }
  return { bitti: false, enlem: r.noktalar[0][0], boylam: r.noktalar[0][1], yakit_l: 0 };
}

async function yanit(oyuncu: Oyuncu, yolculuk: Yolculuk | null, kiralama: Kiralama | null, simdi: Date,
  ayar: Ayarlar) {
  const z = oyunZamani(new Date(oyuncu.baslangic), simdi, ayar.zaman);
  const v = await veri(db);
  const model = kiralama ? v.modeller.get(kiralama.model_id) : undefined;
  const sube = kiralama ? v.subeler.get(kiralama.sube_id) : undefined;
  const gidisSube = oyuncu.gidis ? v.subeler.get(oyuncu.gidis.sube_id) : undefined;
  return {
    sunucu_an: simdi.toISOString(),
    zaman: { toplam_dakika: z.toplamDakika, ilk_tarih: z.ilkTarih, hiz: ayar.zaman.hiz, metin: metin(z) },
    para_kurus: oyuncu.para_kurus,
    arac: { enlem: oyuncu.arac_enlem, boylam: oyuncu.arac_boylam },
    sonraki_teklif_an: oyuncu.sonraki_teklif_an,
    yakit: !model ? null : {
      litre: oyuncu.yakit_l,
      depo_l: model.depo,
      tur: model.yakit,
      fiyat_kurus: ayar.yakit.fiyat_kurus[model.yakit] ?? 0,
      model: `${model.ad} · ${kiralama!.model_yili}`,
    },
    kiralama: !(kiralama && model && sube) ? null : {
      id: kiralama.id,
      model: modelOzeti(model),
      yil: kiralama.model_yili,
      km: kiralama.km,
      renk: kiralama.renk ?? "beyaz",
      tur: kiralama.tur,
      gunluk_kurus: kiralama.gunluk_kurus,
      gunluk_taban_kurus: kiralama.gunluk_taban_kurus,
      pay_orani: kiralama.pay_orani,
      gun: kiralama.gun,
      baslangic: kiralama.baslangic,
      bitis: kiralama.bitis,
      sube: subeOzeti(v, sube),
      indirimler: ayar.kiralama.indirimler, // uzatma fiyatı için
      en_cok_gun: ayar.kiralama.en_cok_gun,
    },
    gidis: !(oyuncu.gidis && gidisSube) ? null : {
      sube: subeOzeti(v, gidisSube),
      rota: oyuncu.gidis.rota,
      baslangic_an: oyuncu.gidis.baslangic_an,
    },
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

/** Yolculuğun toplam yakıtı (yolcuya gidiş + yolcuyla gidiş); eski kayıtlarda 0. */
function yolculukYakiti(y: Yolculuk): number {
  return (y.alisa_rota.yakit_l ?? 0) + (y.yolculuk_rota.yakit_l ?? 0);
}

/** Oyuncu bu şubenin önünde mi (gidiş sürmüyorsa ve yakındaysa). */
function subede(o: Oyuncu, s: { enlem: number; boylam: number }, ayar: Ayarlar): boolean {
  return !o.gidis && mesafeM(o.arac_enlem, o.arac_boylam, s.enlem, s.boylam) <= ayar.kiralama.varis_toleransi_m;
}

/** Oyuncunun o gün bu şubede kiraladığı ilanlar (bir daha gösterilmez). */
async function kiralananIlanlar(oyuncuId: string, subeId: number, gun: number): Promise<Set<string>> {
  const { data, error } = await db.from("kiralamalar").select("ilan")
    .eq("oyuncu_id", oyuncuId).like("ilan", `${subeId}|${gun}|%`);
  if (error) throw error;
  return new Set((data ?? []).map((r) => r.ilan as string));
}

function gunMs(gun: number, ayar: Ayarlar): number {
  return oyunDakikasiMs(gun * 24 * 60, ayar.zaman);
}

// deno-lint-ignore no-explicit-any
async function isle(kullaniciId: string, islem: string, govde: Record<string, any> = {}) {
  const ayar = await ayarlar();
  const simdi = new Date();
  let oyuncu = await oyuncuGetir(kullaniciId, ayar, simdi);
  if (islem === "trafik") return await trafik(oyuncu, simdi, ayar);
  const v = await veri(db);
  const z = oyunZamani(new Date(oyuncu.baslangic), simdi, ayar.zaman);
  let y = await aktifYolculuk(oyuncu.id);
  let kiralama = await aktifKiralama(oyuncu.id);

  // Cevaplanmayan teklif düşer, yeni bekleme başlar.
  if (y && y.durum === "teklif" && simdi > new Date(y.teklif_bitis)) {
    const g = gecis(y.durum, y.gecmis, ["sure_doldu"], simdi);
    await yolculukGuncelle(y, "teklif", g);
    oyuncu = await oyuncuGuncelle(oyuncu.id, {
      sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
    });
    y = null;
  }

  // Şubeye gidiş bittiyse araba şubenin önünde durur.
  if (oyuncu.gidis) {
    const a = gidisAni(oyuncu.gidis, simdi, ayar);
    if (a.bitti) {
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        gidis: null,
        arac_enlem: a.enlem,
        arac_boylam: a.boylam,
        yakit_l: Math.max(0, oyuncu.yakit_l - a.yakit_l),
        sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
      });
    }
  }

  // Kiralama süresi doldu: yolculukta ya da gidişte değilse araba geri alınır.
  if (kiralama && simdi > new Date(kiralama.bitis) && !oyuncu.gidis && (!y || y.durum === "teklif")) {
    y = await teklifiDusur(y, simdi);
    await kiralamayiBitir(kiralama, "sure_doldu");
    kiralama = null;
    oyuncu = await oyuncuGuncelle(oyuncu.id, { yakit_l: 0 });
  }

  const model: Model | undefined = kiralama ? v.modeller.get(kiralama.model_id) : undefined;
  const egri = model ? tuketimEgrisi(model, ayar) : null;

  switch (islem) {
    case "durum": {
      if (!y && egri && !oyuncu.gidis && simdi >= new Date(oyuncu.sonraki_teklif_an)) {
        try {
          const t = await teklifUret(db, [oyuncu.arac_enlem, oyuncu.arac_boylam], z, ayar, egri);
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
      if (oyuncu.yakit_l < yolculukYakiti(y)) throw new OyunHatasi("Yakıt bu yolculuğa yetmiyor.");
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
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        arac_enlem: y.alis.enlem,
        arac_boylam: y.alis.boylam,
        yakit_l: Math.max(0, oyuncu.yakit_l - (y.alisa_rota.yakit_l ?? 0)),
      });
      break;
    }
    case "parayi_al": {
      if (!y || y.durum !== "goturuluyor") throw new OyunHatasi("Bitmiş yolculuk yok.");
      const varis = new Date(y.alis_an).getTime() + oyunDakikasiMs(y.yolculuk_rota.sure_dk, ayar.zaman);
      if (simdi.getTime() + TOLERANS_MS < varis) throw new OyunHatasi("Yolculuk henüz bitmedi.");
      const ucret = y.ucret_kurus as number;
      // Kazançtan pay türündeki kiralamada firmanın payı düşülür.
      const firmaPayi = kiralama?.tur === "pay" ? Math.round(ucret * kiralama.pay_orani) : 0;
      await yolculukGuncelle(y, "goturuluyor", {
        ...gecis(y.durum, y.gecmis, ["varildi", "odendi"], simdi),
        odeme_an: simdi.toISOString(),
      });
      if (kiralama && firmaPayi > 0) {
        await db.from("kiralamalar").update({ odenen_kurus: kiralama.odenen_kurus + firmaPayi })
          .eq("id", kiralama.id);
      }
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        para_kurus: oyuncu.para_kurus + ucret - firmaPayi,
        yakit_l: Math.max(0, oyuncu.yakit_l - (y.yolculuk_rota.yakit_l ?? 0)),
        arac_enlem: y.varis.enlem,
        arac_boylam: y.varis.boylam,
        sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
      });
      y = null;
      break;
    }
    case "yakit_al": {
      // { tutar_kurus } kadar ya da { doldur: true } ile depo dolana kadar. Depodan fazlası alınmaz.
      if (!model) throw new OyunHatasi("Araban yok.");
      const fiyat = ayar.yakit.fiyat_kurus[model.yakit];
      if (!fiyat) throw new OyunHatasi("Bu yakıt şu an satılmıyor.");
      const bos = Math.max(0, model.depo - oyuncu.yakit_l);
      if (bos < 0.01) throw new OyunHatasi("Depo zaten dolu.");
      const istenen = govde.doldur ? bos : Math.min(bos, Number(govde.tutar_kurus ?? 0) / fiyat);
      if (!(istenen > 0)) throw new OyunHatasi("Geçersiz tutar.");
      const litre = Math.min(istenen, oyuncu.para_kurus / fiyat);
      if (litre < 0.01) throw new OyunHatasi("Yakıt alacak paran yok.");
      const tutar = Math.round(litre * fiyat);
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        para_kurus: oyuncu.para_kurus - tutar,
        yakit_l: Math.min(model.depo, oyuncu.yakit_l + litre),
      });
      break;
    }

    // MARK: Rent a car

    case "subeler": {
      // Uygulamadaki liste: oyuncuya en yakın şubeler.
      const yakinlar = yakinSubeler(v, oyuncu.arac_enlem, oyuncu.arac_boylam, ayar.kiralama.yakin_sube_sayisi);
      return { subeler: yakinlar.map(({ s, m }) => subeOzeti(v, s, m)) };
    }
    case "sube_ilanlari": {
      const s = v.subeler.get(Number(govde.sube_id));
      if (!s) throw new OyunHatasi("Şube bulunamadı.");
      const f = v.firmalar.get(s.firma_id)!;
      const yerinde = subede(oyuncu, s, ayar);
      const alinan = await kiralananIlanlar(oyuncu.id, s.id, z.gun);
      const ilanlar = filo(f, s, z.gun, z.yil, v, ayar)
        .filter((i) => !alinan.has(`${s.id}|${z.gun}|${i.no}`))
        .map((i) => ({
          no: i.no,
          model: modelOzeti(v.modeller.get(i.model_id)!),
          yil: i.yil,
          km: i.km,
          tur: i.tur,
          gunluk_kurus: yerinde ? i.yerinde_gunluk_kurus : i.uygulama_gunluk_kurus,
          pay_orani: i.pay_orani,
          renk: i.renk,
        }));
      return {
        sube: subeOzeti(v, s, mesafeM(oyuncu.arac_enlem, oyuncu.arac_boylam, s.enlem, s.boylam)),
        yerinde,
        indirimler: ayar.kiralama.indirimler,
        en_cok_gun: ayar.kiralama.en_cok_gun,
        ilanlar,
      };
    }
    case "kirala": {
      // { sube_id, ilan_no, gun, yerinde }: uygulamadan kiralanan araba oyuncunun yanına gelir,
      // şubede kiralanan şubede verilir. Yeni kiralama eskisini bitirir (kalan gün iade edilmez).
      if (oyuncu.gidis) throw new OyunHatasi("Şubeye giderken kiralanamaz.");
      if (y && y.durum !== "teklif") throw new OyunHatasi("Yolculuk sürerken araba değiştirilemez.");
      const s = v.subeler.get(Number(govde.sube_id));
      if (!s) throw new OyunHatasi("Şube bulunamadı.");
      const f = v.firmalar.get(s.firma_id)!;
      const yerinde = Boolean(govde.yerinde);
      if (yerinde && !subede(oyuncu, s, ayar)) throw new OyunHatasi("Şubede değilsin.");
      const gun = Math.floor(Number(govde.gun));
      if (!(gun >= 1 && gun <= ayar.kiralama.en_cok_gun)) throw new OyunHatasi("Geçersiz gün sayısı.");
      const anahtar = `${s.id}|${z.gun}|${Number(govde.ilan_no)}`;
      if ((await kiralananIlanlar(oyuncu.id, s.id, z.gun)).has(anahtar)) {
        throw new OyunHatasi("Bu araba artık kirada.");
      }
      const ilan = filo(f, s, z.gun, z.yil, v, ayar).find((i) => i.no === Number(govde.ilan_no));
      if (!ilan) throw new OyunHatasi("İlan bulunamadı.");
      const yeniModel = v.modeller.get(ilan.model_id)!;
      const taban = yerinde ? ilan.yerinde_gunluk_kurus : ilan.uygulama_gunluk_kurus;
      const tutar = ilan.tur === "sabit" ? toplamTutar(taban, gun, ayar) : 0;
      if (tutar > oyuncu.para_kurus) throw new OyunHatasi("Paran yetmiyor.");

      y = await teklifiDusur(y, simdi);
      if (kiralama) await kiralamayiBitir(kiralama, "degistirildi");
      const { data, error } = await db.from("kiralamalar").insert({
        oyuncu_id: oyuncu.id,
        sube_id: s.id,
        model_id: ilan.model_id,
        model_yili: ilan.yil,
        km: ilan.km,
        tur: ilan.tur,
        gunluk_kurus: ilan.tur === "sabit" ? Math.round(tutar / gun) : 0,
        gunluk_taban_kurus: taban,
        pay_orani: ilan.pay_orani,
        gun,
        yerinde,
        odenen_kurus: tutar,
        baslangic: simdi.toISOString(),
        bitis: new Date(simdi.getTime() + gunMs(gun, ayar)).toISOString(),
        ilan: anahtar,
        renk: ilan.renk,
      }).select("*").single();
      if (error) throw error;
      kiralama = data as Kiralama;
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        para_kurus: oyuncu.para_kurus - tutar,
        yakit_l: yeniModel.depo, // araba dolu depoyla verilir
        ...(yerinde ? { arac_enlem: s.enlem, arac_boylam: s.boylam } : {}),
        sonraki_teklif_an: new Date(simdi.getTime() + oyunDakikasiMs(5, ayar.zaman)).toISOString(),
      });
      break;
    }
    case "uzat": {
      // { gun }: kiralamaya gün ekler; sabit türde indirimsiz gün başından, eklenen güne göre indirimli.
      if (!kiralama) throw new OyunHatasi("Uzatılacak kiralama yok.");
      const gun = Math.floor(Number(govde.gun));
      if (!(gun >= 1 && kiralama.gun + gun <= ayar.kiralama.en_cok_gun * 2)) {
        throw new OyunHatasi("Geçersiz gün sayısı.");
      }
      const tutar = kiralama.tur === "sabit" ? toplamTutar(kiralama.gunluk_taban_kurus, gun, ayar) : 0;
      if (tutar > oyuncu.para_kurus) throw new OyunHatasi("Paran yetmiyor.");
      const { data, error } = await db.from("kiralamalar").update({
        gun: kiralama.gun + gun,
        odenen_kurus: kiralama.odenen_kurus + tutar,
        bitis: new Date(new Date(kiralama.bitis).getTime() + gunMs(gun, ayar)).toISOString(),
      }).eq("id", kiralama.id).eq("durum", "aktif").select("*").single();
      if (error) throw error;
      kiralama = data as Kiralama;
      oyuncu = await oyuncuGuncelle(oyuncu.id, { para_kurus: oyuncu.para_kurus - tutar });
      break;
    }
    case "subeye_git": {
      // { sube_id }: araba şubeye gerçekten gider, yakıt yanar; giderken yolcu gelmez.
      if (!egri) throw new OyunHatasi("Araban yok.");
      if (oyuncu.gidis) throw new OyunHatasi("Zaten bir şubeye gidiyorsun.");
      if (y && y.durum !== "teklif") throw new OyunHatasi("Yolculuk sürerken şubeye gidilemez.");
      const s = v.subeler.get(Number(govde.sube_id));
      if (!s) throw new OyunHatasi("Şube bulunamadı.");
      if (subede(oyuncu, s, ayar)) throw new OyunHatasi("Zaten bu şubedesin.");
      const rota = await rotaBul(db, [oyuncu.arac_enlem, oyuncu.arac_boylam], [s.enlem, s.boylam], z, ayar, egri);
      if (oyuncu.yakit_l < rota.yakit_l) throw new OyunHatasi("Yakıt bu yola yetmiyor.");
      y = await teklifiDusur(y, simdi);
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        gidis: { sube_id: s.id, rota, baslangic_an: simdi.toISOString() },
      });
      break;
    }
    case "gidisi_birak": {
      // Araba o an olduğu yerde durur; o ana kadarki yakıt yanmış olur.
      if (!oyuncu.gidis) throw new OyunHatasi("Süren bir gidiş yok.");
      const a = gidisAni(oyuncu.gidis, simdi, ayar);
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        gidis: null,
        arac_enlem: a.enlem,
        arac_boylam: a.boylam,
        yakit_l: Math.max(0, oyuncu.yakit_l - a.yakit_l),
        sonraki_teklif_an: new Date(simdi.getTime() + beklemeMs(ayar)).toISOString(),
      });
      break;
    }
    default:
      throw new OyunHatasi(`Bilinmeyen işlem: ${islem}`);
  }
  return await yanit(oyuncu, y, kiralama, simdi, ayar);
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
    return json(await isle(kullanici.user.id, String(govde.islem ?? "durum"), govde));
  } catch (e) {
    if (e instanceof OyunHatasi || e instanceof GecersizGecis) return json({ hata: e.message }, 409);
    console.error(e);
    // deno-lint-ignore no-explicit-any
    const ayrinti = e instanceof Error ? e.message : (e as any)?.message ?? JSON.stringify(e);
    return json({ hata: "Sunucu hatası.", ayrinti }, 500);
  }
});
