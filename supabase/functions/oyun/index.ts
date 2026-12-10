// Korsansın oyun sunucusu. Telefon sadece ekranı gösterir; bütün kurallar burada.
//
// İstek: POST { islem, ...}
//   Yolculuk: durum | kabul | ret | yolcuyu_al | parayi_al | yakit_al | trafik
//   Rent a car: subeler | sube_ilanlari | kirala | uzat | subeye_git | gidisi_birak | arabaya_gec
//   Şoförler: is_arayanlar | ilan_ver | ilanlarim | ise_al | sofor_ata | isten_cikar | zam_cevap | soforlerim
// Yanıt: oyuncunun güncel durumu (oyun saati, para, konum, sürdüğü kiralama, şubeye gidiş, aktif yolculuk,
// filo: şoförlü ve boştaki arabalar, şoförler, gün sonu raporu); listeleyen işlemler kendi listelerini döner.
//
// Birden fazla araba (10.12): oyuncu birini kendisi sürer (konumu ve yakıtı oyuncular tablosunda),
// diğerleri şoförlü ya da boştadır (konumu ve yakıtı kiralamalar tablosunda). Şoförlü arabalar her
// istekte ilerletilir (sofor.ts).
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
import { type Rota, rotaBul, yenidenZamanla } from "./rota.ts";
import {
  belgeleriUret, onayAni, onaylanmaliMi, ortalamaPuan, type SagHesabi, sagAktif, sagPuani, sagUcreti,
} from "./sag.ts";
import {
  adayBul, ayril, cvOzeti, defterEkle, type FiloBaglami, type FiloDurumu, filoyuIlerlet, gununAdaylari, ilanBasvurulari,
  iseAl, type IsIlani, SoforHatasi, soforOzeti,
} from "./sofor.ts";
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
  // deno-lint-ignore no-explicit-any
  gun_raporu: any;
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
  kullanan: "oyuncu" | "sofor" | "bos";
  sofor_id: string | null;
  enlem: number | null;
  boylam: number | null;
  yakit_l: number | null;
  sonraki_is_an: string | null;
  plaka: string;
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

/** Oyuncunun kendi sürdüğü kiralama. */
async function surulenKiralama(oyuncuId: string): Promise<Kiralama | null> {
  const { data, error } = await db.from("kiralamalar").select("*")
    .eq("oyuncu_id", oyuncuId).eq("durum", "aktif").eq("kullanan", "oyuncu").maybeSingle();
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

async function sagHesabi(oyuncuId: string): Promise<SagHesabi | null> {
  const { data, error } = await db.from("sag_hesaplari").select("*").eq("oyuncu_id", oyuncuId).maybeSingle();
  if (error) throw error;
  return data as SagHesabi | null;
}

async function sagGuncelle(oyuncuId: string, degisiklik: Partial<SagHesabi>): Promise<SagHesabi> {
  const { data, error } = await db.from("sag_hesaplari").update(degisiklik).eq("oyuncu_id", oyuncuId)
    .select("*").single();
  if (error) throw error;
  return data as SagHesabi;
}

/** ŞAG ekranı: hesap, belgeler, paketler, puan ve bugünkü ŞAG kazancı. */
async function sagOzeti(h: SagHesabi | null, surulen: Kiralama | null, oyuncu: Oyuncu, simdi: Date, ayar: Ayarlar) {
  const paketler = Object.entries(ayar.sag.paketler).map(([id, p]) => ({ id, ...p }));
  if (!h) return { durum: "yok", paketler, en_eski_model_yili: ayar.sag.en_eski_model_yili };
  const z = oyunZamani(new Date(oyuncu.baslangic), simdi, ayar.zaman);
  // Bugünün (oyun günü) başladığı gerçek an.
  const gunBasi = new Date(new Date(oyuncu.baslangic).getTime() +
    oyunDakikasiMs((z.gun - 1) * 1440 - ayar.zaman.baslangic_saati * 60, ayar.zaman));
  const { data, error } = await db.from("yolculuklar").select("ucret_kurus")
    .eq("oyuncu_id", oyuncu.id).eq("kaynak", "sag").eq("durum", "odendi").gte("odeme_an", gunBasi.toISOString());
  if (error) throw error;
  const paketVar = !!h.paket_bitis && new Date(h.paket_bitis) > simdi;
  return {
    durum: h.durum,
    ad_soyad: h.ad_soyad,
    kiralama_id: h.kiralama_id,
    plaka: h.plaka,
    belgeler: h.belgeler,
    basvuru_an: h.basvuru_an,
    onay_an: h.onay_an,
    paket_turu: paketVar ? h.paket_turu : null,
    paket_bitis: paketVar ? h.paket_bitis : null,
    musait: h.musait,
    aktif: sagAktif(h, surulen?.id, simdi),
    kayitli_arabada: !!surulen && surulen.id === h.kiralama_id,
    puan: ortalamaPuan(h),
    puan_sayisi: h.puan_sayisi,
    bugun: { yolculuk: (data ?? []).length, kazanc_kurus: (data ?? []).reduce((t, r) => t + r.ucret_kurus, 0) },
    paketler,
    en_eski_model_yili: ayar.sag.en_eski_model_yili,
  };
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

/** Şoförlü ve boştaki arabalar: haritada yürütmek için konum, yakıt, şoför ve süren yolculuk. */
async function filoOzeti(f: FiloDurumu, ayar: Ayarlar, bugun: number) {
  const v = await veri(db);
  // Şoförlerin bugünkü defteri (haritadaki kartta).
  const soforIdleri = f.kiralamalar.map((k) => k.sofor_id).filter(Boolean) as string[];
  const bugunku = new Map<string, { yolculuk: number; gelir: number }>();
  if (soforIdleri.length) {
    const { data, error } = await db.from("sofor_gunleri").select("sofor_id, yolculuk, gelir")
      .in("sofor_id", soforIdleri).eq("gun", bugun);
    if (error) throw error;
    for (const d of data ?? []) bugunku.set(d.sofor_id, { yolculuk: d.yolculuk, gelir: Number(d.gelir) });
  }
  return await Promise.all(f.kiralamalar.map(async (k) => {
    const model = v.modeller.get(k.model_id)!;
    const sube = v.subeler.get(k.sube_id)!;
    const s = f.soforler.find((x) => x.id === k.sofor_id);
    const y = f.yolculuklar.get(k.id);
    return {
      id: k.id,
      plaka: k.plaka,
      model: modelOzeti(model),
      yil: k.model_yili,
      km: k.km,
      renk: k.renk ?? "beyaz",
      tur: k.tur,
      gunluk_kurus: k.gunluk_kurus,
      gunluk_taban_kurus: k.gunluk_taban_kurus,
      pay_orani: k.pay_orani,
      gun: k.gun,
      baslangic: k.baslangic,
      bitis: k.bitis,
      sube: subeOzeti(v, sube),
      indirimler: ayar.kiralama.indirimler, // uzatma fiyatı için
      en_cok_gun: ayar.kiralama.en_cok_gun,
      kullanan: k.kullanan,
      enlem: k.enlem,
      boylam: k.boylam,
      yakit_l: k.yakit_l ?? 0,
      sonraki_is_an: k.sonraki_is_an,
      sofor: s ? await soforOzeti(db, s) : null,
      bugun: s ? bugunku.get(s.id) ?? { yolculuk: 0, gelir: 0 } : null,
      yolculuk: !y ? null : {
        id: y.id,
        yolcu_adi: y.yolcu_adi,
        alis: y.alis,
        varis: y.varis,
        alisa_rota: y.alisa_rota,
        yolculuk_rota: y.yolculuk_rota,
        ucret_kurus: y.ucret_kurus,
        baslangic_an: y.baslangic_an,
        alis_an: y.alis_an,
        bitis_an: y.bitis_an,
      },
    };
  }));
}

/** Telefonun bir sonraki filo olayında (yolculuk bitişi, yeni iş) durumu yenilemesi için. */
function filoSonrakiAn(f: FiloDurumu): string | null {
  let en: number | null = null;
  for (const k of f.kiralamalar) {
    if (k.kullanan !== "sofor") continue;
    const y = f.yolculuklar.get(k.id);
    const an = y ? new Date(y.bitis_an).getTime() : k.sonraki_is_an ? new Date(k.sonraki_is_an).getTime() : null;
    if (an != null && (en == null || an < en)) en = an;
  }
  return en == null ? null : new Date(en).toISOString();
}

async function yanit(oyuncu: Oyuncu, yolculuk: Yolculuk | null, kiralama: Kiralama | null, simdi: Date,
  ayar: Ayarlar, filo: FiloDurumu) {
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
      plaka: kiralama.plaka,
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
    filo: await filoOzeti(filo, ayar, z.gun),
    filo_sonraki_an: filoSonrakiAn(filo),
    soforler: await Promise.all(filo.soforler.map((s) => soforOzeti(db, s))),
    gun_raporu: oyuncu.gun_raporu ?? null,
    yolculuk: yolculuk && {
      id: yolculuk.id,
      durum: yolculuk.durum,
      yolcu_adi: yolculuk.yolcu_adi,
      alis: yolculuk.alis,
      varis: yolculuk.varis,
      alisa_rota: yolculuk.alisa_rota,
      yolculuk_rota: yolculuk.yolculuk_rota,
      ucret_kurus: yolculuk.ucret_kurus,
      kaynak: yolculuk.kaynak ?? "korsan",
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

  // Şoförlü arabalar şimdiye kadar ilerler, biten günler kapanır (para değişebilir: oyuncu yeniden okunur).
  const baglam: FiloBaglami = {
    db, ayar, oyuncuId: oyuncu.id, baslangic: new Date(oyuncu.baslangic), simdi, modeller: v.modeller,
  };
  let filoD = await filoyuIlerlet(baglam);
  if (filoD.rapor) {
    oyuncu = await oyuncuGuncelle(oyuncu.id, {
      gun_raporu: {
        gunler: filoD.raporGunleri,
        satirlar: filoD.rapor,
        toplam_bizim: filoD.rapor.reduce((t, x) => t + x.bizim, 0),
      },
    });
  } else {
    oyuncu = await oyuncuGetir(kullaniciId, ayar, simdi);
  }
  let filoDegisti = false;

  let y = await aktifYolculuk(oyuncu.id);
  let kiralama = await surulenKiralama(oyuncu.id);
  let sag = await sagHesabi(oyuncu.id);
  if (onaylanmaliMi(sag, simdi)) sag = await sagGuncelle(oyuncu.id, { durum: "onayli" });
  // ŞAG'da müsaitken yolcu daha sık gelir.
  const bekleme = () =>
    beklemeMs(ayar) * (sagAktif(sag, kiralama?.id, simdi) ? ayar.sag.bekleme_carpani : 1);

  // Cevaplanmayan teklif düşer, yeni bekleme başlar.
  if (y && y.durum === "teklif" && simdi > new Date(y.teklif_bitis)) {
    const g = gecis(y.durum, y.gecmis, ["sure_doldu"], simdi);
    await yolculukGuncelle(y, "teklif", g);
    oyuncu = await oyuncuGuncelle(oyuncu.id, {
      sonraki_teklif_an: new Date(simdi.getTime() + bekleme()).toISOString(),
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
        sonraki_teklif_an: new Date(simdi.getTime() + bekleme()).toISOString(),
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

  // Araba yolcuya vardıysa yolcu kendiliğinden alınır; alış anı arabanın vardığı an (Orhun, 10.12).
  if (y && y.durum === "yolcuya_gidiliyor") {
    const varis = new Date(new Date(y.kabul_an).getTime() + oyunDakikasiMs(y.alisa_rota.sure_dk, ayar.zaman));
    if (simdi.getTime() + TOLERANS_MS >= varis.getTime()) {
      const alisAni = varis > simdi ? simdi : varis;
      // Yolcuyla yolculuk alış anında başlar: süre ve trafik o saate göre.
      const yolculukRota = egri
        ? await yenidenZamanla(db, y.yolculuk_rota, oyunZamani(new Date(oyuncu.baslangic), alisAni, ayar.zaman), ayar, egri)
        : y.yolculuk_rota;
      // Aynı anda gelen iki istekten yalnız biri alır; diğeri güncel hâli okur.
      const { data, error } = await db.from("yolculuklar").update({
        ...gecis(y.durum, y.gecmis, ["yolcu_arabada", "goturuluyor"], alisAni),
        alis_an: alisAni.toISOString(),
        yolculuk_rota: yolculukRota,
      }).eq("id", y.id).eq("durum", "yolcuya_gidiliyor").select("*").maybeSingle();
      if (error) throw error;
      if (data) {
        y = data as Yolculuk;
        oyuncu = await oyuncuGuncelle(oyuncu.id, {
          arac_enlem: y.alis.enlem,
          arac_boylam: y.alis.boylam,
          yakit_l: Math.max(0, oyuncu.yakit_l - (y.alisa_rota.yakit_l ?? 0)),
        });
      } else {
        y = await aktifYolculuk(oyuncu.id);
        oyuncu = (await oyuncuGetir(kullaniciId, ayar, simdi));
      }
    }
  }

  switch (islem) {
    case "durum": {
      if (!y && egri && !oyuncu.gidis && simdi >= new Date(oyuncu.sonraki_teklif_an)) {
        try {
          const t = await teklifUret(db, [oyuncu.arac_enlem, oyuncu.arac_boylam], z, ayar, egri);
          // Müsaitken yolcuların çoğu ŞAG'dan gelir: km başına ŞAG ücreti, kartta "ŞAG'dan geldi".
          const sagdan = sagAktif(sag, kiralama?.id, simdi) && Math.random() < ayar.sag.oran;
          const { data, error } = await db.from("yolculuklar").insert({
            oyuncu_id: oyuncu.id,
            kiralama_id: kiralama?.id ?? null,
            durum: "teklif",
            ...t,
            kaynak: sagdan ? "sag" : "korsan",
            ucret_kurus: sagdan ? sagUcreti(t.yolculuk_rota.mesafe_m, ayar) : t.ucret_kurus,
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
      if (!egri) throw new OyunHatasi("Araban yok.");
      // Yolcuya gidiş şimdi başlıyor: süre ve trafik bu saate göre (teklif saatler önce gelmiş olabilir).
      const alisaRota = await yenidenZamanla(db, y.alisa_rota, z, ayar, egri);
      if (oyuncu.yakit_l < (alisaRota.yakit_l ?? 0) + (y.yolculuk_rota.yakit_l ?? 0)) {
        throw new OyunHatasi("Yakıt bu yolculuğa yetmiyor.");
      }
      y = await yolculukGuncelle(y, "teklif", {
        ...gecis(y.durum, y.gecmis, ["yolcuya_gidiliyor"], simdi),
        kabul_an: simdi.toISOString(),
        alisa_rota: alisaRota,
      });
      break;
    }
    case "ret": {
      if (!y || y.durum !== "teklif") throw new OyunHatasi("Reddedilecek teklif yok.");
      await yolculukGuncelle(y, "teklif", gecis(y.durum, y.gecmis, ["reddedildi"], simdi));
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        sonraki_teklif_an: new Date(simdi.getTime() + bekleme()).toISOString(),
      });
      y = null;
      break;
    }
    case "yolcuyu_al": {
      // Yolcu artık kendiliğinden alınıyor (aşağıdaki yolcuyuAl); eski sürüm uygulamalar için zararsız.
      if (!y || (y.durum !== "yolcuya_gidiliyor" && y.durum !== "goturuluyor")) {
        throw new OyunHatasi("Alınacak yolcu yok.");
      }
      if (y.durum === "yolcuya_gidiliyor") throw new OyunHatasi("Araba henüz yolcuya varmadı.");
      break;
    }
    case "parayi_al": {
      if (!y || y.durum !== "goturuluyor") throw new OyunHatasi("Bitmiş yolculuk yok.");
      const varis = new Date(y.alis_an).getTime() + oyunDakikasiMs(y.yolculuk_rota.sure_dk, ayar.zaman);
      if (simdi.getTime() + TOLERANS_MS < varis) throw new OyunHatasi("Yolculuk henüz bitmedi.");
      const ucret = y.ucret_kurus as number;
      // Kazançtan pay türündeki kiralamada firmanın payı düşülür.
      const firmaPayi = kiralama?.tur === "pay" ? Math.round(ucret * kiralama.pay_orani) : 0;
      // ŞAG yolcusu inerken puan verir.
      const puan = y.kaynak === "sag" ? sagPuani(ayar) : null;
      await yolculukGuncelle(y, "goturuluyor", {
        ...gecis(y.durum, y.gecmis, ["varildi", "odendi"], simdi),
        odeme_an: simdi.toISOString(),
        ...(puan ? { puan } : {}),
      });
      if (puan && sag) {
        sag = await sagGuncelle(oyuncu.id, { puan_toplam: sag.puan_toplam + puan, puan_sayisi: sag.puan_sayisi + 1 });
      }
      if (kiralama && firmaPayi > 0) {
        await db.from("kiralamalar").update({ odenen_kurus: kiralama.odenen_kurus + firmaPayi })
          .eq("id", kiralama.id);
      }
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        para_kurus: oyuncu.para_kurus + ucret - firmaPayi,
        yakit_l: Math.max(0, oyuncu.yakit_l - (y.yolculuk_rota.yakit_l ?? 0)),
        arac_enlem: y.varis.enlem,
        arac_boylam: y.varis.boylam,
        sonraki_teklif_an: new Date(simdi.getTime() + bekleme()).toISOString(),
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
    case "yakit_doldur": {
      // Şirketim → Yakıt: { kiralama_idler } seçilen arabaların depoları verilen sırayla doldurulur.
      // Para biterse son araba yarım dolar, kalanlar dolmaz. Şoförlü arabada yakıt o şoförün defterine de
      // masraf olarak yazılır (şoförün kendi doldurmasıyla aynı muhasebe).
      const idler: string[] = Array.isArray(govde.kiralama_idler) ? govde.kiralama_idler.map(String) : [];
      if (!idler.length) throw new OyunHatasi("Araba seçilmedi.");
      const { data, error } = await db.from("kiralamalar").select("*")
        .eq("oyuncu_id", oyuncu.id).eq("durum", "aktif").in("id", idler);
      if (error) throw error;
      const sirali = ((data ?? []) as Kiralama[]).sort((a, b) => idler.indexOf(a.id) - idler.indexOf(b.id));
      let para = oyuncu.para_kurus, oyuncuYakit = oyuncu.yakit_l, dolan = 0, depoDolu = 0;
      for (const k of sirali) {
        const m = v.modeller.get(k.model_id);
        const fiyat = m ? ayar.yakit.fiyat_kurus[m.yakit] : 0;
        if (!m || !fiyat) continue;
        const mevcut = k.kullanan === "oyuncu" ? oyuncuYakit : Number(k.yakit_l ?? 0);
        const bos = Math.max(0, m.depo - mevcut);
        if (bos < 0.01) {
          depoDolu++;
          continue;
        }
        const litre = Math.min(bos, para / fiyat);
        if (litre < 0.01) break;
        const tutar = Math.round(litre * fiyat);
        para -= tutar;
        dolan++;
        if (k.kullanan === "oyuncu") {
          oyuncuYakit = Math.min(m.depo, mevcut + litre);
          continue;
        }
        const { error: e2 } = await db.from("kiralamalar").update({ yakit_l: Math.min(m.depo, mevcut + litre) })
          .eq("id", k.id);
        if (e2) throw e2;
        if (k.kullanan === "sofor" && k.sofor_id) {
          await defterEkle(baglam, k.sofor_id, k.id, [{ gun: z.gun, yakit: tutar }]);
        }
      }
      if (!dolan) throw new OyunHatasi(depoDolu === sirali.length ? "Depolar zaten dolu." : "Yakıt alacak paran yok.");
      oyuncu = await oyuncuGuncelle(oyuncu.id, { para_kurus: para, yakit_l: oyuncuYakit });
      filoDegisti = true;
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
      // { sube_id, ilan_no, gun, yerinde, kullanim: ben | bos }: uygulamadan kiralanan araba oyuncunun
      // yanına gelir, şubede kiralanan şubede verilir. "ben": oyuncu yeni arabaya geçer, eskisi olduğu
      // yerde boşta kalır. "bos": yeni araba boşta bekler (şoför atanabilir). Arabası yoksa hep "ben".
      const kullanim = govde.kullanim === "bos" && kiralama ? "bos" : "ben";
      if (kullanim === "ben" && oyuncu.gidis) throw new OyunHatasi("Şubeye giderken arabaya geçilemez.");
      if (kullanim === "ben" && y && y.durum !== "teklif") {
        throw new OyunHatasi("Yolculuk sürerken araba değiştirilemez.");
      }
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

      if (kullanim === "ben") {
        y = await teklifiDusur(y, simdi);
        if (kiralama) await bosaBirak(kiralama, oyuncu);
      }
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
        kullanan: kullanim === "ben" ? "oyuncu" : "bos",
        // Boşta bekleyen arabanın kendi konumu ve yakıtı (dolu depo).
        ...(kullanim === "bos"
          ? {
            enlem: yerinde ? s.enlem : oyuncu.arac_enlem,
            boylam: yerinde ? s.boylam : oyuncu.arac_boylam,
            yakit_l: yeniModel.depo,
          }
          : {}),
      }).select("*").single();
      if (error) throw error;
      if (kullanim === "ben") {
        kiralama = data as Kiralama;
        oyuncu = await oyuncuGuncelle(oyuncu.id, {
          para_kurus: oyuncu.para_kurus - tutar,
          yakit_l: yeniModel.depo, // araba dolu depoyla verilir
          ...(yerinde ? { arac_enlem: s.enlem, arac_boylam: s.boylam } : {}),
          sonraki_teklif_an: new Date(simdi.getTime() + oyunDakikasiMs(5, ayar.zaman)).toISOString(),
        });
      } else {
        oyuncu = await oyuncuGuncelle(oyuncu.id, { para_kurus: oyuncu.para_kurus - tutar });
        filoDegisti = true;
      }
      break;
    }
    case "arabaya_gec": {
      // { kiralama_id }: boştaki arabaya geçilir; oyuncunun konumu ve yakıtı o arabanınki olur,
      // eski araba olduğu yerde boşta kalır.
      if (oyuncu.gidis) throw new OyunHatasi("Şubeye giderken arabaya geçilemez.");
      if (y && y.durum !== "teklif") throw new OyunHatasi("Yolculuk sürerken araba değiştirilemez.");
      const { data: hedef, error } = await db.from("kiralamalar").select("*").eq("id", String(govde.kiralama_id))
        .eq("oyuncu_id", oyuncu.id).eq("durum", "aktif").eq("kullanan", "bos").maybeSingle();
      if (error) throw error;
      if (!hedef) throw new OyunHatasi("Bu araba boşta değil.");
      y = await teklifiDusur(y, simdi);
      if (kiralama) await bosaBirak(kiralama, oyuncu);
      const { data: gecilen, error: e2 } = await db.from("kiralamalar")
        .update({ kullanan: "oyuncu", sofor_id: null, sonraki_is_an: null })
        .eq("id", hedef.id).eq("kullanan", "bos").select("*").single();
      if (e2) throw e2;
      kiralama = gecilen as Kiralama;
      oyuncu = await oyuncuGuncelle(oyuncu.id, {
        arac_enlem: hedef.enlem ?? oyuncu.arac_enlem,
        arac_boylam: hedef.boylam ?? oyuncu.arac_boylam,
        yakit_l: hedef.yakit_l ?? 0,
        sonraki_teklif_an: new Date(simdi.getTime() + bekleme()).toISOString(),
      });
      filoDegisti = true;
      break;
    }
    case "uzat": {
      // { gun, kiralama_id? }: kiralamaya gün ekler; sabit türde indirimsiz gün başından, eklenen güne göre
      // indirimli. kiralama_id yoksa oyuncunun sürdüğü araba.
      let hedef: Kiralama | null = kiralama;
      if (govde.kiralama_id && govde.kiralama_id !== kiralama?.id) {
        const { data, error } = await db.from("kiralamalar").select("*").eq("id", String(govde.kiralama_id))
          .eq("oyuncu_id", oyuncu.id).eq("durum", "aktif").maybeSingle();
        if (error) throw error;
        hedef = data as Kiralama | null;
      }
      if (!hedef) throw new OyunHatasi("Uzatılacak kiralama yok.");
      const gun = Math.floor(Number(govde.gun));
      if (!(gun >= 1 && hedef.gun + gun <= ayar.kiralama.en_cok_gun * 2)) {
        throw new OyunHatasi("Geçersiz gün sayısı.");
      }
      const tutar = hedef.tur === "sabit" ? toplamTutar(hedef.gunluk_taban_kurus, gun, ayar) : 0;
      if (tutar > oyuncu.para_kurus) throw new OyunHatasi("Paran yetmiyor.");
      const { data, error } = await db.from("kiralamalar").update({
        gun: hedef.gun + gun,
        odenen_kurus: hedef.odenen_kurus + tutar,
        bitis: new Date(new Date(hedef.bitis).getTime() + gunMs(gun, ayar)).toISOString(),
      }).eq("id", hedef.id).eq("durum", "aktif").select("*").single();
      if (error) throw error;
      if (hedef.id === kiralama?.id) kiralama = data as Kiralama;
      else filoDegisti = true;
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
        sonraki_teklif_an: new Date(simdi.getTime() + bekleme()).toISOString(),
      });
      break;
    }

    // MARK: Şoförler

    case "is_arayanlar": {
      // O oyun gününün iş arayanları (işe alınanlar çıkar).
      const { data, error } = await db.from("soforler").select("kaynak").eq("oyuncu_id", oyuncu.id)
        .like("kaynak", `g|${z.gun}|%`);
      if (error) throw error;
      const alinan = new Set((data ?? []).map((x) => x.kaynak as string));
      const adaylar = gununAdaylari(oyuncu.id, z.gun, ayar).filter((a) => !alinan.has(a.anahtar));
      return {
        gun: z.gun,
        piyasa_maasi_kurus: ayar.sofor.piyasa_maasi_kurus,
        bizim_pay: ayar.sofor.bizim_pay,
        adaylar: await Promise.all(adaylar.map((a) => cvOzeti(db, a))),
      };
    }
    case "ilan_ver": {
      // { is_turu: maas | ortak, maas_kurus }: 1 oyun günü yayında kalır; aynı anda tek ilan.
      const isTuru = govde.is_turu === "ortak" ? "ortak" : govde.is_turu === "maas" ? "maas" : null;
      if (!isTuru) throw new OyunHatasi("İş türü seç.");
      const maas = isTuru === "maas" ? Math.round(Number(govde.maas_kurus) / 100) * 100 : 0;
      const piyasa = ayar.sofor.piyasa_maasi_kurus;
      if (isTuru === "maas" && !(maas >= piyasa * 0.2 && maas <= piyasa * 5)) {
        throw new OyunHatasi("Maaş geçersiz.");
      }
      const { data: acik, error: e1 } = await db.from("is_ilanlari").select("id").eq("oyuncu_id", oyuncu.id)
        .gt("bitis", simdi.toISOString()).limit(1);
      if (e1) throw e1;
      if (acik?.length) throw new OyunHatasi("Yayında bir ilanın var.");
      const { error } = await db.from("is_ilanlari").insert({
        oyuncu_id: oyuncu.id,
        is_turu: isTuru,
        maas_kurus: maas,
        baslangic: simdi.toISOString(),
        bitis: new Date(simdi.getTime() + gunMs(ayar.sofor.ilan.sure_gun, ayar)).toISOString(),
      });
      if (error) throw error;
      return await ilanlarim(oyuncu.id, simdi, ayar);
    }
    case "ilanlarim":
      return await ilanlarim(oyuncu.id, simdi, ayar);
    case "ise_al": {
      // { anahtar, kiralama_id? }: aday listeden ("g|...") ya da ilan başvurusundan ("i|..."). Araba
      // verilirse hemen çalışmaya başlar, verilmezse bekler.
      const aday = await adayBul(db, oyuncu.id, String(govde.anahtar ?? ""), z.gun, simdi, ayar);
      const s = await iseAl(db, oyuncu.id, aday, z.gun);
      if (govde.kiralama_id) await soforuAta(oyuncu.id, s, String(govde.kiralama_id), simdi, baglam, z.gun);
      filoDegisti = true;
      break;
    }
    case "sofor_ata": {
      // { sofor_id, kiralama_id | null }: şoförü boştaki arabaya koyar; null ise arabadan alır.
      const s = await soforGetir(oyuncu.id, String(govde.sofor_id));
      await soforuAta(oyuncu.id, s, govde.kiralama_id ? String(govde.kiralama_id) : null, simdi, baglam, z.gun);
      filoDegisti = true;
      break;
    }
    case "isten_cikar": {
      const s = await soforGetir(oyuncu.id, String(govde.sofor_id));
      await ayril(baglam, s, z.gun, "cikarildi");
      filoDegisti = true;
      break;
    }
    case "zam_cevap": {
      // { sofor_id, kabul }: kabul edilirse yeni maaş geçerli olur, reddedilirse şoför bırakır.
      const s = await soforGetir(oyuncu.id, String(govde.sofor_id));
      if (s.zam_istegi_kurus == null) throw new OyunHatasi("Bekleyen zam isteği yok.");
      if (govde.kabul) {
        const { error } = await db.from("soforler").update({
          maas_kurus: s.zam_istegi_kurus, zam_istegi_kurus: null, zam_istegi_gunu: null, son_zam_gunu: z.gun,
        }).eq("id", s.id);
        if (error) throw error;
      } else {
        await ayril(baglam, s, z.gun, "zam_reddedildi");
      }
      filoDegisti = true;
      break;
    }
    case "soforlerim": {
      // Şoförler (ayrılanlar dahil son 3 gün), açık özellikleri ve son 7 günün defteri.
      const { data, error } = await db.from("soforler").select("*").eq("oyuncu_id", oyuncu.id)
        .or(`durum.neq.ayrildi,ayrilma_gunu.gte.${z.gun - 3}`).order("ise_baslama", { ascending: true });
      if (error) throw error;
      const liste = (data ?? []) as Record<string, unknown>[];
      const { data: defter, error: e2 } = liste.length
        ? await db.from("sofor_gunleri").select("*").in("sofor_id", liste.map((x) => x.id as string))
          .gte("gun", z.gun - 6).order("gun", { ascending: false })
        : { data: [], error: null };
      if (e2) throw e2;
      return {
        gun: z.gun,
        bizim_pay: ayar.sofor.bizim_pay,
        soforler: await Promise.all(liste.map(async (s) => ({
          ...(await soforOzeti(db, s)),
          ayrilma_nedeni: s.ayrilma_nedeni ?? null,
          defter: (defter ?? []).filter((d) => d.sofor_id === s.id).map((d) => ({
            gun: d.gun,
            yolculuk: d.yolculuk,
            gelir: d.gelir,
            bahsis: d.bahsis,
            yakit: d.yakit,
            hasar: d.hasar,
            ceza: d.ceza,
            firma_payi: d.firma_payi,
            kira: d.kira,
            kavga: d.kavga,
            kaza: d.kaza,
            maas: d.maas,
            oyuncu_payi: d.oyuncu_payi,
            sofor_payi: d.sofor_payi,
            kapandi: d.kapandi,
          })),
        }))),
      };
    }
    case "sirketim":
      return await sirketim(oyuncu, z.gun, v, ayar);
    case "sag": {
      // ŞAG ekranı; durum yanıtında da sag özeti var.
      break;
    }
    case "sag_basvur": {
      // { ad_soyad, kiralama_id }: seçilen arabayla başvuru; belgeler üretilir, inceleme başlar.
      // Onaylı hesapta araba değiştirmek de yeni başvurudur (yeniden incelenir).
      const adSoyad = String(govde.ad_soyad ?? "").trim().replace(/\s+/g, " ");
      if (adSoyad.length < 5 || adSoyad.length > 40 || !adSoyad.includes(" ")) {
        throw new OyunHatasi("Ad ve soyadını yaz.");
      }
      const { data: k, error } = await db.from("kiralamalar").select("*").eq("oyuncu_id", oyuncu.id)
        .eq("durum", "aktif").eq("id", String(govde.kiralama_id ?? "")).maybeSingle();
      if (error) throw error;
      if (!k) throw new OyunHatasi("Araba bulunamadı.");
      const ka = k as Kiralama;
      if (ka.model_yili < ayar.sag.en_eski_model_yili) {
        throw new OyunHatasi(`Araba en az ${ayar.sag.en_eski_model_yili} model olmalı.`);
      }
      if (sag?.durum === "inceleniyor") throw new OyunHatasi("Başvurun inceleniyor.");
      const m = v.modeller.get(ka.model_id)!;
      const sb = v.subeler.get(ka.sube_id);
      const firma = sb ? v.firmalar.get(sb.firma_id)?.ad : undefined;
      const renk = { beyaz: "Beyaz", gri: "Gri", siyah: "Siyah", gumus: "Gümüş", lacivert: "Lacivert",
        kirmizi: "Kırmızı" }[ka.renk ?? "beyaz"] ?? "Beyaz";
      const satir = {
        oyuncu_id: oyuncu.id,
        durum: "inceleniyor",
        kiralama_id: ka.id,
        plaka: ka.plaka,
        ad_soyad: adSoyad,
        belgeler: belgeleriUret(adSoyad, {
          plaka: ka.plaka, model: m.ad, yil: ka.model_yili, renk, sahibi: `${firma ?? "Rent a Car"} Otomotiv A.Ş.`,
        }, z),
        basvuru_an: simdi.toISOString(),
        onay_an: onayAni(simdi, ayar).toISOString(),
        musait: false,
      };
      const { data: yeni, error: e2 } = await db.from("sag_hesaplari").upsert(satir).select("*").single();
      if (e2) throw e2;
      sag = yeni as SagHesabi;
      break;
    }
    case "sag_paket_al": {
      // { paket }: süre var olan paketin bitişine eklenir. Para peşin.
      if (sag?.durum !== "onayli") throw new OyunHatasi("Hesabın henüz onaylanmadı.");
      const p = ayar.sag.paketler[String(govde.paket ?? "")];
      if (!p) throw new OyunHatasi("Böyle bir paket yok.");
      if (oyuncu.para_kurus < p.kurus) throw new OyunHatasi("Paket için paran yetmiyor.");
      const bas = sag.paket_bitis && new Date(sag.paket_bitis) > simdi ? new Date(sag.paket_bitis) : simdi;
      oyuncu = await oyuncuGuncelle(oyuncu.id, { para_kurus: oyuncu.para_kurus - p.kurus });
      sag = await sagGuncelle(oyuncu.id, {
        paket_turu: String(govde.paket),
        paket_bitis: new Date(bas.getTime() + oyunDakikasiMs(p.dk, ayar.zaman)).toISOString(),
      });
      break;
    }
    case "sag_musait": {
      // { acik }: Müsait / Meşgul. Açınca sıradaki yolcu ŞAG hızıyla gelir.
      if (!sag || sag.durum !== "onayli") throw new OyunHatasi("Hesabın henüz onaylanmadı.");
      const acik = govde.acik === true;
      if (acik && !(sag.paket_bitis && new Date(sag.paket_bitis) > simdi)) throw new OyunHatasi("Önce paket al.");
      sag = await sagGuncelle(oyuncu.id, { musait: acik });
      if (acik && !y) {
        const yakin = new Date(simdi.getTime() + bekleme());
        if (yakin < new Date(oyuncu.sonraki_teklif_an)) {
          oyuncu = await oyuncuGuncelle(oyuncu.id, { sonraki_teklif_an: yakin.toISOString() });
        }
      }
      break;
    }
    case "rapor_goruldu": {
      oyuncu = await oyuncuGuncelle(oyuncu.id, { gun_raporu: null });
      break;
    }
    default:
      throw new OyunHatasi(`Bilinmeyen işlem: ${islem}`);
  }
  if (filoDegisti) filoD = await filoyuIlerlet(baglam);
  if (filoDegisti) oyuncu = await oyuncuGetir(kullaniciId, ayar, simdi);
  return {
    ...(await yanit(oyuncu, y, kiralama, simdi, ayar, filoD)),
    sag: await sagOzeti(sag, kiralama, oyuncu, simdi, ayar),
  };
}

/** Şirketim uygulaması: bütün arabalar (aktif + son bitenler) gün gün kazancıyla, şoförlerin gün gün
 *  defteri ve oyuncunun kendi yolculukları. Kazanç = bize kalan (oyuncu payı ya da firma payı düşülmüş ücret). */
async function sirketim(oyuncu: Oyuncu, bugun: number, v: Awaited<ReturnType<typeof veri>>, ayar: Ayarlar) {
  const a = ayar.sirketim;
  const baslangic = new Date(oyuncu.baslangic);
  const [aktif, biten, soforler, defter, yolculuklar] = await Promise.all([
    db.from("kiralamalar").select("*").eq("oyuncu_id", oyuncu.id).eq("durum", "aktif"),
    db.from("kiralamalar").select("*").eq("oyuncu_id", oyuncu.id).neq("durum", "aktif")
      .order("bitis", { ascending: false }).limit(a.biten_araba),
    db.from("soforler").select("*").eq("oyuncu_id", oyuncu.id).order("ise_baslama", { ascending: true }),
    db.from("sofor_gunleri").select("*").eq("oyuncu_id", oyuncu.id).gte("gun", bugun - a.gun_sayisi + 1)
      .order("gun", { ascending: false }),
    db.from("yolculuklar").select("id, kiralama_id, yolcu_adi, alis, varis, ucret_kurus, alis_an, odeme_an, " +
      "mesafe:yolculuk_rota->mesafe_m, sure:yolculuk_rota->sure_dk")
      .eq("oyuncu_id", oyuncu.id).eq("durum", "odendi").order("odeme_an", { ascending: false })
      .limit(a.yolculuk),
  ]);
  for (const r of [aktif, biten, soforler, defter, yolculuklar]) if (r.error) throw r.error;
  const kiralamalar = [...(aktif.data ?? []), ...(biten.data ?? [])] as Kiralama[];
  const kiraBul = new Map(kiralamalar.map((k) => [k.id, k]));
  const soforAdi = new Map((soforler.data ?? []).map((s) => [s.id as string, s.ad as string]));

  // Oyuncunun yolculukları: firma payı (pay türündeki kiralamada) düşülmüş kazanç ve oyun günü.
  // deno-lint-ignore no-explicit-any
  const benim = (yolculuklar.data ?? []).map((y: any) => {
    const k = y.kiralama_id ? kiraBul.get(y.kiralama_id) : undefined;
    const firma = k?.tur === "pay" ? Math.round(y.ucret_kurus * k.pay_orani) : 0;
    const z = oyunZamani(baslangic, new Date(y.odeme_an), ayar.zaman);
    return {
      id: y.id,
      kiralama_id: y.kiralama_id,
      plaka: k?.plaka ?? null,
      yolcu_adi: y.yolcu_adi,
      alis: y.alis,
      varis: y.varis,
      ucret_kurus: y.ucret_kurus,
      firma_payi_kurus: firma,
      kazanc_kurus: y.ucret_kurus - firma,
      mesafe_m: Number(y.mesafe ?? 0),
      sure_dk: Number(y.sure ?? 0),
      alis_an: y.alis_an,
      odeme_an: y.odeme_an,
      gun: z.gun,
      saat: `${String(z.saat).padStart(2, "0")}:${String(z.dakika).padStart(2, "0")}`,
    };
  });

  // Araba başına gün gün: şoför defteri + oyuncunun kendi yolculukları.
  type Gun = { gun: number; yolculuk: number; gelir: number; masraf: number; kazanc: number };
  const gunler = new Map<string, Map<number, Gun>>();
  const gunAl = (kid: string, gun: number) => {
    const m = gunler.get(kid) ?? new Map<number, Gun>();
    gunler.set(kid, m);
    const g = m.get(gun) ?? { gun, yolculuk: 0, gelir: 0, masraf: 0, kazanc: 0 };
    m.set(gun, g);
    return g;
  };
  const toplamlar = new Map<string, { yolculuk: number; kazanc: number }>();
  const topla = (kid: string, yolculuk: number, kazanc: number) => {
    const t = toplamlar.get(kid) ?? { yolculuk: 0, kazanc: 0 };
    t.yolculuk += yolculuk;
    t.kazanc += kazanc;
    toplamlar.set(kid, t);
  };
  for (const d of defter.data ?? []) {
    if (!d.kiralama_id) continue;
    const gelir = Number(d.gelir) + Number(d.bahsis);
    const masraf = Number(d.yakit) + Number(d.hasar) + Number(d.ceza) + Number(d.firma_payi) + Number(d.maas);
    const g = gunAl(d.kiralama_id, d.gun);
    g.yolculuk += d.yolculuk;
    g.gelir += gelir;
    g.masraf += masraf;
    g.kazanc += Number(d.oyuncu_payi);
  }
  for (const y of benim) {
    if (!y.kiralama_id) continue;
    if (y.gun > bugun - a.gun_sayisi) {
      const g = gunAl(y.kiralama_id, y.gun);
      g.yolculuk += 1;
      g.gelir += y.ucret_kurus;
      g.masraf += y.firma_payi_kurus;
      g.kazanc += y.kazanc_kurus;
    }
  }
  for (const [kid, m] of gunler) for (const g of m.values()) topla(kid, g.yolculuk, g.kazanc);

  return {
    gun: bugun,
    gun_sayisi: a.gun_sayisi,
    yakit_fiyatlari: ayar.yakit.fiyat_kurus, // litre başına kuruş, yakıt türüne göre
    arabalar: kiralamalar.map((k) => {
      const model = v.modeller.get(k.model_id)!;
      const sube = v.subeler.get(k.sube_id);
      return {
        id: k.id,
        plaka: k.plaka,
        model: modelOzeti(model),
        yil: k.model_yili,
        km: k.km,
        renk: k.renk ?? "beyaz",
        sahiplik: "kiralik",
        tur: k.tur,
        gunluk_kurus: k.gunluk_kurus,
        pay_orani: k.pay_orani,
        gun: k.gun,
        odenen_kurus: k.odenen_kurus,
        baslangic: k.baslangic,
        bitis: k.bitis,
        durum: k.durum,
        kullanan: k.kullanan,
        sofor: k.sofor_id ? { id: k.sofor_id, ad: soforAdi.get(k.sofor_id) ?? "" } : null,
        yakit_l: k.kullanan === "oyuncu" ? oyuncu.yakit_l : (k.yakit_l ?? 0),
        sube: sube ? subeOzeti(v, sube) : null,
        toplam: { yolculuk: toplamlar.get(k.id)?.yolculuk ?? 0, kazanc: Math.round(toplamlar.get(k.id)?.kazanc ?? 0) },
        gunler: [...(gunler.get(k.id)?.values() ?? [])].sort((x, y) => y.gun - x.gun)
          .map((g) => ({ ...g, gelir: Math.round(g.gelir), masraf: Math.round(g.masraf), kazanc: Math.round(g.kazanc) })),
      };
    }),
    soforler: await Promise.all((soforler.data ?? []).filter((s) => s.durum !== "ayrildi" || (s.ayrilma_gunu ?? 0) >= bugun - a.gun_sayisi)
      .map(async (s) => ({
        ...(await soforOzeti(db, s)),
        plaka: s.kiralama_id ? kiraBul.get(s.kiralama_id)?.plaka ?? null : null,
        defter: (defter.data ?? []).filter((d) => d.sofor_id === s.id).map((d) => ({
          gun: d.gun,
          yolculuk: d.yolculuk,
          gelir: Math.round(Number(d.gelir) + Number(d.bahsis)),
          masraf: Math.round(Number(d.yakit) + Number(d.hasar) + Number(d.ceza) + Number(d.firma_payi) + Number(d.kira)),
          maas: Math.round(Number(d.maas)),
          oyuncu_payi: Math.round(Number(d.oyuncu_payi)),
          sofor_payi: Math.round(Number(d.sofor_payi)),
          kapandi: d.kapandi,
        })),
      }))),
    yolculuklar: benim,
  };
}

/** Oyuncunun sürdüğü arabayı olduğu yerde, kendi yakıtıyla boşa bırakır. */
async function bosaBirak(k: Kiralama, o: Oyuncu) {
  const { error } = await db.from("kiralamalar").update({
    kullanan: "bos", enlem: o.arac_enlem, boylam: o.arac_boylam, yakit_l: o.yakit_l, sonraki_is_an: null,
  }).eq("id", k.id).eq("kullanan", "oyuncu");
  if (error) throw error;
}

async function soforGetir(oyuncuId: string, id: string) {
  const { data, error } = await db.from("soforler").select("*").eq("id", id).eq("oyuncu_id", oyuncuId)
    .neq("durum", "ayrildi").maybeSingle();
  if (error) throw error;
  if (!data) throw new OyunHatasi("Şoför bulunamadı.");
  // deno-lint-ignore no-explicit-any
  return data as Record<string, any>;
}

/** Şoförü bir arabaya koyar (ya da kiralamaId null ise arabadan alır). Eski arabası boşa düşer,
 *  süren yolculuğu iptal olur. */
// deno-lint-ignore no-explicit-any
async function soforuAta(oyuncuId: string, s: Record<string, any>, kiralamaId: string | null, simdi: Date,
  _b: FiloBaglami, _gun: number) {
  if (kiralamaId && kiralamaId === s.kiralama_id) return;
  let hedef = null;
  if (kiralamaId) {
    const { data, error } = await db.from("kiralamalar").select("*").eq("id", kiralamaId)
      .eq("oyuncu_id", oyuncuId).eq("durum", "aktif").eq("kullanan", "bos").maybeSingle();
    if (error) throw error;
    if (!data) throw new OyunHatasi("Bu araba boşta değil.");
    hedef = data;
  }
  if (s.kiralama_id) {
    await db.from("sofor_yolculuklari").update({ islendi: true, sonuc: { iptal: true } })
      .eq("kiralama_id", s.kiralama_id).eq("islendi", false);
    await db.from("kiralamalar").update({ kullanan: "bos", sofor_id: null, sonraki_is_an: null })
      .eq("id", s.kiralama_id).eq("durum", "aktif");
  }
  if (hedef) {
    const { error } = await db.from("kiralamalar").update({
      kullanan: "sofor", sofor_id: s.id, sonraki_is_an: simdi.toISOString(),
    }).eq("id", hedef.id).eq("kullanan", "bos");
    if (error) throw error;
  }
  const { error } = await db.from("soforler").update({
    durum: hedef ? "calisiyor" : "bekliyor", kiralama_id: hedef ? hedef.id : null,
  }).eq("id", s.id);
  if (error) throw error;
}

/** Oyuncunun son ilanları ve gelmiş başvuruları (işe alınanlar çıkar). */
async function ilanlarim(oyuncuId: string, simdi: Date, ayar: Ayarlar) {
  const { data, error } = await db.from("is_ilanlari").select("*").eq("oyuncu_id", oyuncuId)
    .order("baslangic", { ascending: false }).limit(5);
  if (error) throw error;
  const ilanlar = (data ?? []) as IsIlani[];
  const { data: alinan, error: e2 } = await db.from("soforler").select("kaynak").eq("oyuncu_id", oyuncuId)
    .like("kaynak", "i|%");
  if (e2) throw e2;
  const alinanlar = new Set((alinan ?? []).map((x) => x.kaynak as string));
  return {
    piyasa_maasi_kurus: ayar.sofor.piyasa_maasi_kurus,
    bizim_pay: ayar.sofor.bizim_pay,
    ilanlar: await Promise.all(ilanlar.map(async (i) => {
      const acik = simdi < new Date(i.bitis);
      const gelen = ilanBasvurulari(i, ayar)
        .filter((a) => new Date(a.geldi_an!) <= simdi && !alinanlar.has(a.anahtar));
      return {
        id: i.id,
        is_turu: i.is_turu,
        maas_kurus: i.maas_kurus,
        baslangic: i.baslangic,
        bitis: i.bitis,
        acik,
        // Süresi dolan ilanın başvuruları artık işe alınamaz.
        basvurular: acik ? await Promise.all(gelen.map((a) => cvOzeti(db, a))) : [],
        basvuru_sayisi: gelen.length,
      };
    })),
  };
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
    if (e instanceof OyunHatasi || e instanceof GecersizGecis || e instanceof SoforHatasi) {
      return json({ hata: e.message }, 409);
    }
    console.error(e);
    // deno-lint-ignore no-explicit-any
    const ayrinti = e instanceof Error ? e.message : (e as any)?.message ?? JSON.stringify(e);
    return json({ hata: "Sunucu hatası.", ayrinti }, 500);
  }
});
