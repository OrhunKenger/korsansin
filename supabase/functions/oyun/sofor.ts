// Şoförler (10.12 kararları): iş arayanlar, ilan başvuruları, şoförlü arabaların yolculukları ve gün defteri.
//
// - İş arayanlar ve başvurular tohumdan üretilir (stok tablosu yok): o günün listesi (oyuncu, gün)
//   tohumundan, bir ilanın başvuruları ilanın kimliğinden. İşe alınan aday soforler tablosuna yazılır.
// - Şoförlü araba her istekte ilerletilir: biten yolculuk işlenir (ücret, özellik etkileri, para,
//   defter), sıradaki yolculuk kurulur. Oyuncu uzun süre girmediyse aradaki süre şoförün son
//   yolculuklarının ortalamasıyla özetlenir (rota hesaplanmaz, istek hızlı kalır).
// - Gün sonu: maaşlı şoförün maaşı ödenir (ödenemezse bırakır); ortak şoförde masraflar düşülür,
//   kalanın bizim payı (ayar) bize, gerisi şoföre. Zarar günü şoför sıfır alır, zarar bizde kalır.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import { aralik, karistir, type Model, rastgele, tamAralik, tuketimEgrisi } from "./kiralama.ts";
import type { Rota } from "./rota.ts";
import { teklifUret } from "./teklif.ts";
import { oyunDakikasiMs, oyunZamani } from "./zaman.ts";

export const IYI = ["durust", "hizli", "sadik", "tutumlu", "guler_yuzlu", "dikkatli"];
export const KOTU = ["acgozlu", "asabi", "sakar", "hiz_tutkunu"];
export const SAF = "saf";
/** Bir şoförde birlikte olamayan özellikler. */
const ZIT: Record<string, string> = {
  durust: "acgozlu", acgozlu: "durust", dikkatli: "sakar", sakar: "dikkatli",
  guler_yuzlu: "asabi", asabi: "guler_yuzlu", hizli: "hiz_tutkunu", hiz_tutkunu: "hizli",
};

export class SoforHatasi extends Error {}

// deno-lint-ignore no-explicit-any
type Satir = Record<string, any>;

export interface Aday {
  anahtar: string;
  ad: string;
  yas: number;
  cinsiyet: "erkek" | "kadin";
  yuz_no: number;
  deneyim: number;
  deneyim_gercek: number;
  is_turu: "maas" | "ortak";
  maas_kurus: number;
  ozellikler: string[];
  gizli: string[];
  cebe_orani: number;
  geldi_an?: string;
}

export interface IsIlani {
  id: string;
  oyuncu_id: string;
  is_turu: "maas" | "ortak";
  maas_kurus: number;
  baslangic: string;
  bitis: string;
}

/** Metni tohuma çevirir (oyuncu ya da ilan kimliği). */
export function metinTohum(s: string): number {
  const kodlar: number[] = [];
  for (let i = 0; i < s.length; i++) kodlar.push(s.charCodeAt(i));
  return karistir(...kodlar);
}

const sinirla = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));

// MARK: Aday üretimi

function adayUret(
  r: () => number, anahtar: string, ayar: Ayarlar,
  ilan?: { is_turu: "maas" | "ortak"; maas_kurus: number; kalite: number },
): Aday {
  const a = ayar.sofor;
  const cinsiyet = r() < a.kadin_orani ? "kadin" : "erkek";
  const adlar = cinsiyet === "kadin" ? a.kadin_adlari : a.erkek_adlari;
  const soyadlar = ayar.teklif.soyadlar;
  const ad = `${adlar[Math.floor(r() * adlar.length)]} ${soyadlar[Math.floor(r() * soyadlar.length)]}`;
  const yas = tamAralik(r, a.yas[0], a.yas[1]);
  const enCokDeneyim = Math.max(0, Math.min(yas - 19, 35));
  const deneyimGercek = tamAralik(r, 0, enCokDeneyim);
  const abart = r() < a.deneyim_abartma.ihtimal;
  const deneyim = abart
    ? Math.min(enCokDeneyim, deneyimGercek + tamAralik(r, a.deneyim_abartma.yil[0], a.deneyim_abartma.yil[1]))
    : deneyimGercek;

  // Özellikler: ilanda maaş yüksekse iyi özellik ihtimali artar (kalite −1..+1).
  const kalite = ilan?.kalite ?? 0;
  const iyiA = a.iyi_agirlik * (1 + kalite * 0.6);
  const kotuA = a.kotu_agirlik * (1 - kalite * 0.6);
  const safA = a.saf_agirlik;
  const sayi = tamAralik(r, a.ozellik_sayisi[0], a.ozellik_sayisi[1]);
  const ozellikler: string[] = [];
  for (let deneme = 0; ozellikler.length < sayi && deneme < 60; deneme++) {
    const s = r() * (iyiA + kotuA + safA);
    const havuz = s < iyiA ? IYI : s < iyiA + kotuA ? KOTU : [SAF];
    const o = havuz[Math.floor(r() * havuz.length)];
    if (ozellikler.includes(o) || (ZIT[o] && ozellikler.includes(ZIT[o]))) continue;
    ozellikler.push(o);
  }
  // Kötü özelliklerin bir kısmı CV'de görünmez; maaş beklentisine de yansımaz.
  const gizli = ozellikler.filter((o) => KOTU.includes(o) && r() < a.gizli_ihtimal);
  const gorunen = ozellikler.filter((o) => !gizli.includes(o));

  const is_turu = ilan?.is_turu ?? (r() < a.ortak_ihtimal ? "ortak" : "maas");
  let maas = 0;
  const m = a.maas;
  let c = 1 + Math.min(m.deneyim_tavan, deneyim * m.deneyim_yil_basi);
  for (const o of gorunen) if (IYI.includes(o)) c *= 1 + aralik(r, m.iyi_ozellik[0], m.iyi_ozellik[1]);
  if (ozellikler.includes(SAF)) c *= m.saf_carpani;
  c *= aralik(r, m.oynama[0], m.oynama[1]);
  if (is_turu === "maas") {
    maas = ilan
      ? ilan.maas_kurus
      : Math.max(m.yuvarla_kurus, Math.round(a.piyasa_maasi_kurus * c / m.yuvarla_kurus) * m.yuvarla_kurus);
  }
  const cebe_orani = ozellikler.includes("durust")
    ? 0
    : ozellikler.includes("acgozlu")
    ? aralik(r, a.cebe.acgozlu[0], a.cebe.acgozlu[1])
    : aralik(r, a.cebe.normal[0], a.cebe.normal[1]);
  return {
    anahtar, ad, yas, cinsiyet, yuz_no: Math.floor(r() * 1e9), deneyim, deneyim_gercek: deneyimGercek,
    is_turu, maas_kurus: maas, ozellikler, gizli, cebe_orani,
  };
}

/** O oyun gününün iş arayanları (5-20 arası, rastgele). */
export function gununAdaylari(oyuncuId: string, gun: number, ayar: Ayarlar): Aday[] {
  const t = metinTohum(oyuncuId);
  const r = rastgele(karistir(t, gun, 31337));
  const n = tamAralik(r, ayar.sofor.aday_sayisi[0], ayar.sofor.aday_sayisi[1]);
  const liste: Aday[] = [];
  for (let no = 0; no < n; no++) {
    liste.push(adayUret(rastgele(karistir(t, gun, no, 7717)), `g|${gun}|${no}`, ayar));
  }
  return liste;
}

/** İlanın başvuruları ve her birinin geliş anı. Maaş piyasanın üstündeyse daha çok ve daha iyi başvuru. */
export function ilanBasvurulari(ilan: IsIlani, ayar: Ayarlar): Aday[] {
  const a = ayar.sofor;
  const t = metinTohum(ilan.id);
  const r = rastgele(karistir(t, 4242));
  let f = 1, kalite = 0;
  if (ilan.is_turu === "maas") {
    const oran = ilan.maas_kurus / a.piyasa_maasi_kurus;
    f = sinirla(oran ** 2, 0.15, 4);
    kalite = sinirla((oran - 1) * 1.5, -1, 1);
  }
  const n = sinirla(Math.round(a.ilan.temel_basvuru * f * aralik(r, 0.6, 1.4)), a.ilan.en_az_basvuru,
    a.ilan.en_cok_basvuru);
  const bas = new Date(ilan.baslangic).getTime();
  const sure = new Date(ilan.bitis).getTime() - bas;
  const liste: Aday[] = [];
  for (let no = 0; no < n; no++) {
    const aday = adayUret(rastgele(karistir(t, no, 991)), `i|${ilan.id}|${no}`, ayar,
      { is_turu: ilan.is_turu, maas_kurus: ilan.maas_kurus, kalite });
    aday.geldi_an = new Date(bas + aralik(r, 0.02, 0.98) * sure).toISOString();
    liste.push(aday);
  }
  return liste.sort((x, y) => x.geldi_an!.localeCompare(y.geldi_an!));
}

// MARK: Yüzler

interface Yuz {
  id: number;
  cinsiyet: string;
  yas_bandi: string;
  dosya: string;
}

let yuzOnbellek: { liste: Yuz[]; an: number } | null = null;

async function yuzler(db: SupabaseClient): Promise<Yuz[]> {
  if (!yuzOnbellek || Date.now() - yuzOnbellek.an > 300_000) {
    const { data, error } = await db.from("yuzler").select("id, cinsiyet, yas_bandi, dosya").order("id");
    if (error) throw error;
    yuzOnbellek = { liste: (data ?? []) as Yuz[], an: Date.now() };
  }
  return yuzOnbellek.liste;
}

export function yasBandi(yas: number): "genc" | "orta" | "yasli" {
  return yas < 35 ? "genc" : yas <= 50 ? "orta" : "yasli";
}

export function yuzAdresi(dosya: string): string {
  return `${Deno.env.get("SUPABASE_URL")}/storage/v1/object/public/yuzler/${dosya}`;
}

/** Adayın yüzü: cinsiyet ve yaş bandına uyan havuzdan, tohumla. Havuz boşsa yok. */
export async function yuzSec(db: SupabaseClient, aday: { cinsiyet: string; yas: number; yuz_no: number }) {
  const hepsi = await yuzler(db);
  let uygun = hepsi.filter((y) => y.cinsiyet === aday.cinsiyet && y.yas_bandi === yasBandi(aday.yas));
  if (!uygun.length) uygun = hepsi.filter((y) => y.cinsiyet === aday.cinsiyet);
  if (!uygun.length) return null;
  return uygun[aday.yuz_no % uygun.length];
}

async function yuzIdAdresi(db: SupabaseClient, id: number | null): Promise<string | null> {
  if (id == null) return null;
  const y = (await yuzler(db)).find((x) => x.id === id);
  return y ? yuzAdresi(y.dosya) : null;
}

/** CV'nin telefona giden hali: gizli özellikler ve gerçek deneyim yok. */
export async function cvOzeti(db: SupabaseClient, a: Aday) {
  const yuz = await yuzSec(db, a);
  return {
    anahtar: a.anahtar,
    ad: a.ad,
    yas: a.yas,
    cinsiyet: a.cinsiyet,
    yuz: yuz ? yuzAdresi(yuz.dosya) : null,
    deneyim: a.deneyim,
    is_turu: a.is_turu,
    maas_kurus: a.maas_kurus,
    ozellikler: a.ozellikler.filter((o) => !a.gizli.includes(o)),
    geldi_an: a.geldi_an ?? null,
  };
}

/** Anahtardan adayı yeniden üretir ve işe alınabilir mi bakar. */
export async function adayBul(
  db: SupabaseClient, oyuncuId: string, anahtar: string, bugun: number, simdi: Date, ayar: Ayarlar,
): Promise<Aday> {
  const [tur, a, b] = anahtar.split("|");
  if (tur === "g") {
    if (Number(a) !== bugun) throw new SoforHatasi("Bu kişi artık iş aramıyor.");
    const aday = gununAdaylari(oyuncuId, bugun, ayar).find((x) => x.anahtar === anahtar);
    if (!aday) throw new SoforHatasi("Aday bulunamadı.");
    return aday;
  }
  if (tur === "i") {
    const { data, error } = await db.from("is_ilanlari").select("*").eq("id", a).eq("oyuncu_id", oyuncuId)
      .maybeSingle();
    if (error) throw error;
    if (!data) throw new SoforHatasi("İlan bulunamadı.");
    const ilan = data as IsIlani;
    if (simdi > new Date(ilan.bitis)) throw new SoforHatasi("İlanın süresi doldu.");
    const aday = ilanBasvurulari(ilan, ayar).find((x) => x.anahtar === `i|${a}|${b}`);
    if (!aday || new Date(aday.geldi_an!) > simdi) throw new SoforHatasi("Başvuru bulunamadı.");
    return aday;
  }
  throw new SoforHatasi("Geçersiz aday.");
}

/** Adayı işe alır (araba atanmadan, bekliyor). */
export async function iseAl(db: SupabaseClient, oyuncuId: string, aday: Aday, bugun: number) {
  const yuz = await yuzSec(db, aday);
  const { data, error } = await db.from("soforler").insert({
    oyuncu_id: oyuncuId,
    kaynak: aday.anahtar,
    ad: aday.ad,
    yas: aday.yas,
    cinsiyet: aday.cinsiyet,
    yuz_id: yuz?.id ?? null,
    deneyim: aday.deneyim,
    deneyim_gercek: aday.deneyim_gercek,
    is_turu: aday.is_turu,
    maas_kurus: aday.maas_kurus,
    ozellikler: aday.ozellikler,
    acik_ozellikler: aday.ozellikler.filter((o) => !aday.gizli.includes(o)),
    cebe_orani: aday.cebe_orani,
    durum: "bekliyor",
    ise_baslama_gunu: bugun,
    son_kapanan_gun: bugun - 1,
    son_zam_gunu: bugun,
  }).select("*").single();
  if (error) {
    if ((error as { code?: string }).code === "23505") throw new SoforHatasi("Bu kişiyi zaten işe aldın.");
    throw error;
  }
  return data as Satir;
}

// MARK: Şoförlü arabalar

interface Etki {
  teslim: number; // şoförün teslim ettiği (ücret + bahşiş − cebe)
  ucret: number; // alınan ücret (kavgada 0, kandırılınca yarısı)
  bahsis: number;
  cebe: number;
  ceza: number;
  hasar: number;
  kavga: boolean;
  kaza: boolean;
  kandirildi: boolean;
}

/** Yolculuğun özellik etkileri. */
function yolculukEtkisi(s: Satir, ucret: number, ayar: Ayarlar, r: () => number = Math.random): Etki {
  const a = ayar.sofor;
  const o: string[] = s.ozellikler ?? [];
  let alinan = ucret, bahsis = 0, ceza = 0, hasar = 0;
  let kavga = false, kaza = false, kandirildi = false;
  if (o.includes("asabi") && r() < a.asabi_kavga) {
    kavga = true;
    alinan = 0;
  }
  if (!kavga && o.includes(SAF) && r() < a.saf_kandirilma.ihtimal) {
    kandirildi = true;
    alinan = Math.round(alinan * a.saf_kandirilma.oran);
  }
  if (!kavga && o.includes("guler_yuzlu") && r() < a.guler_yuz.ihtimal) {
    bahsis = Math.round(alinan * aralik(r, a.guler_yuz.oran[0], a.guler_yuz.oran[1]));
  }
  if (o.includes("hiz_tutkunu") && r() < a.ceza.ihtimal) {
    ceza = Math.round(aralik(r, a.ceza.kurus[0], a.ceza.kurus[1]) / 100) * 100;
  }
  const kazaIhtimali = o.includes("dikkatli") ? 0 : o.includes("sakar") ? a.kaza.sakar : a.kaza.normal;
  if (r() < kazaIhtimali) {
    kaza = true;
    hasar = Math.round(aralik(r, a.kaza.hasar_kurus[0], a.kaza.hasar_kurus[1]) / 100) * 100;
  }
  const cebe = Math.round((alinan + bahsis) * (s.cebe_orani ?? 0));
  return { teslim: alinan + bahsis - cebe, ucret: alinan, bahsis, cebe, ceza, hasar, kavga, kaza, kandirildi };
}

const hizCarpani = (s: Satir, ayar: Ayarlar) =>
  (s.ozellikler ?? []).some((o: string) => o === "hizli" || o === "hiz_tutkunu") ? ayar.sofor.hizli_carpan : 1;
const yakitCarpani = (s: Satir, ayar: Ayarlar) =>
  (s.ozellikler ?? []).includes("tutumlu") ? ayar.sofor.tutumlu_carpan : 1;

function hizlandir(r: Rota, c: number): Rota {
  if (c === 1) return r;
  return { ...r, sureler: r.sureler.map((x) => x * c), sure_dk: r.sure_dk * c };
}

function beklemeMs(ayar: Ayarlar, r: () => number = Math.random): number {
  const a = ayar.teklif;
  return oyunDakikasiMs(a.en_az_bekleme_dk + r() * (a.en_fazla_bekleme_dk - a.en_az_bekleme_dk), ayar.zaman);
}

/** Ortaya çıkan gizli özellikler. */
function acilanlar(s: Satir, e: { kaza: boolean; ceza: number; kavga: boolean }): string[] {
  const o: string[] = s.ozellikler ?? [];
  const acik: string[] = s.acik_ozellikler ?? [];
  const yeni: string[] = [];
  if (e.kaza && o.includes("sakar") && !acik.includes("sakar")) yeni.push("sakar");
  if (e.ceza > 0 && o.includes("hiz_tutkunu") && !acik.includes("hiz_tutkunu")) yeni.push("hiz_tutkunu");
  if (e.kavga && o.includes("asabi") && !acik.includes("asabi")) yeni.push("asabi");
  return yeni;
}

interface Defter {
  yolculuk: number;
  gelir: number;
  bahsis: number;
  cebe: number;
  yakit: number;
  hasar: number;
  ceza: number;
  firma_payi: number;
  kavga: number;
  kaza: number;
}
const bosDefter = (): Defter => ({
  yolculuk: 0, gelir: 0, bahsis: 0, cebe: 0, yakit: 0, hasar: 0, ceza: 0, firma_payi: 0, kavga: 0, kaza: 0,
});

export interface FiloBaglami {
  db: SupabaseClient;
  ayar: Ayarlar;
  oyuncuId: string;
  baslangic: Date; // oyuncunun oyun saati başlangıcı
  simdi: Date;
  modeller: Map<number, Model>;
}

const gunu = (b: FiloBaglami, an: Date) =>
  oyunZamani(b.baslangic, an < b.baslangic ? b.baslangic : an, b.ayar.zaman).gun;

async function paraEkle(b: FiloBaglami, tutar: number): Promise<number> {
  const { data, error } = await b.db.rpc("para_ekle", { oyuncu_: b.oyuncuId, tutar: Math.round(tutar) });
  if (error) throw error;
  return Number(data);
}

/** Deftere ekler; her gün en fazla bir kere (tek sorgu). */
export async function defterEkle(b: FiloBaglami, soforId: string, kiralamaId: string | null,
  satirlar: (Partial<Defter> & { gun: number })[]) {
  if (!satirlar.length) return;
  const { error } = await b.db.rpc("defter_ekle", {
    sofor_: soforId, oyuncu_: b.oyuncuId, kiralama_: kiralamaId, satirlar,
  });
  if (error) throw error;
}

async function soforGuncelle(b: FiloBaglami, s: Satir, degisiklik: Satir) {
  const { error } = await b.db.from("soforler").update(degisiklik).eq("id", s.id);
  if (error) throw error;
  Object.assign(s, degisiklik);
}

async function kiralamaGuncelle(b: FiloBaglami, k: Satir, degisiklik: Satir) {
  const { error } = await b.db.from("kiralamalar").update(degisiklik).eq("id", k.id);
  if (error) throw error;
  Object.assign(k, degisiklik);
}

/** Biten yolculuğu işler (bir kere: islendi bayrağıyla). */
async function yolculuguIsle(b: FiloBaglami, y: Satir, k: Satir, s: Satir) {
  const { data, error } = await b.db.from("sofor_yolculuklari").update({ islendi: true })
    .eq("id", y.id).eq("islendi", false).select("id").maybeSingle();
  if (error) throw error;
  if (!data) return; // başka istek işledi

  const e = yolculukEtkisi(s, y.ucret_kurus, b.ayar);
  const firma = k.tur === "pay" ? Math.round(e.ucret * (k.pay_orani ?? 0)) : 0;
  const gun = gunu(b, new Date(y.bitis_an));
  await b.db.from("sofor_yolculuklari").update({ sonuc: { ...e, firma_payi: firma } }).eq("id", y.id);
  await defterEkle(b, s.id, k.id, [{
    gun,
    yolculuk: 1, gelir: e.teslim, bahsis: e.bahsis, cebe: e.cebe, hasar: e.hasar, ceza: e.ceza,
    firma_payi: firma, kavga: e.kavga ? 1 : 0, kaza: e.kaza ? 1 : 0,
  }]);
  // Maaşlıda kazanç anında bizim; masraflar (firma payı, ceza, hasar) her türde anında bizden.
  const giden = firma + e.ceza + e.hasar;
  const tutar = s.is_turu === "maas" ? e.teslim - giden : -giden;
  if (tutar !== 0) await paraEkle(b, tutar);
  if (firma > 0) await kiralamaGuncelle(b, k, { odenen_kurus: (k.odenen_kurus ?? 0) + firma });

  const yeni = acilanlar(s, e);
  if (yeni.length) await soforGuncelle(b, s, { acik_ozellikler: [...(s.acik_ozellikler ?? []), ...yeni] });
  const bitis = new Date(y.bitis_an);
  await kiralamaGuncelle(b, k, {
    enlem: y.varis.enlem,
    boylam: y.varis.boylam,
    sonraki_is_an: new Date(bitis.getTime() + beklemeMs(b.ayar)).toISOString(),
  });
}

/** Şoförün son yolculuklarından ortalama döngü (ms), ücret ve yakıt. */
async function ortalama(b: FiloBaglami, s: Satir) {
  const a = b.ayar.sofor;
  const { data, error } = await b.db.from("sofor_yolculuklari")
    .select("ucret_kurus, baslangic_an, bitis_an, a_yakit:alisa_rota->yakit_l, y_yakit:yolculuk_rota->yakit_l")
    .eq("sofor_id", s.id).eq("islendi", true).order("bitis_an", { ascending: false }).limit(a.ozet_gecmis);
  if (error) throw error;
  const t = b.ayar.teklif;
  const ortBekleme = oyunDakikasiMs((t.en_az_bekleme_dk + t.en_fazla_bekleme_dk) / 2, b.ayar.zaman);
  const satirlar = (data ?? []) as Satir[];
  if (!satirlar.length) {
    const v = a.ozet_varsayilan;
    return { dongu: oyunDakikasiMs(v.dongu_dk, b.ayar.zaman), ucret: v.ucret_kurus, yakit: v.yakit_l };
  }
  let sure = 0, ucret = 0, yakit = 0;
  for (const r of satirlar) {
    sure += new Date(r.bitis_an).getTime() - new Date(r.baslangic_an).getTime();
    ucret += r.ucret_kurus;
    yakit += (Number(r.a_yakit) || 0) + (Number(r.y_yakit) || 0);
  }
  const n = satirlar.length;
  return { dongu: sure / n + ortBekleme, ucret: Math.round(ucret / n), yakit: yakit / n };
}

/** Oyuncunun girmediği uzun süreyi özetler: ortalama yolculuklarla deftere ve paraya yazar. */
async function ozetle(b: FiloBaglami, k: Satir, s: Satir, bas: Date, son: Date,
  ort: { dongu: number; ucret: number; yakit: number }) {
  const n = Math.floor((son.getTime() - bas.getTime()) / ort.dongu);
  if (n <= 0) return;
  const model = b.modeller.get(k.model_id);
  const fiyat = model ? b.ayar.yakit.fiyat_kurus[model.yakit] ?? 0 : 0;
  const gunluk = new Map<number, Defter>();
  let para = 0;
  const acik = new Set<string>(s.acik_ozellikler ?? []);
  let firmaToplam = 0;
  for (let i = 0; i < n; i++) {
    const an = new Date(bas.getTime() + (i + 1) * ort.dongu);
    const g = gunu(b, an);
    const d = gunluk.get(g) ?? bosDefter();
    const e = yolculukEtkisi(s, ort.ucret, b.ayar);
    const firma = k.tur === "pay" ? Math.round(e.ucret * (k.pay_orani ?? 0)) : 0;
    const yakit = Math.round(ort.yakit * yakitCarpani(s, b.ayar) * fiyat);
    d.yolculuk++;
    d.gelir += e.teslim;
    d.bahsis += e.bahsis;
    d.cebe += e.cebe;
    d.hasar += e.hasar;
    d.ceza += e.ceza;
    d.firma_payi += firma;
    d.yakit += yakit;
    d.kavga += e.kavga ? 1 : 0;
    d.kaza += e.kaza ? 1 : 0;
    gunluk.set(g, d);
    firmaToplam += firma;
    const giden = firma + e.ceza + e.hasar + yakit;
    para += s.is_turu === "maas" ? e.teslim - giden : -giden;
    for (const o of acilanlar({ ...s, acik_ozellikler: [...acik] }, e)) acik.add(o);
  }
  await defterEkle(b, s.id, k.id, [...gunluk].map(([gun, d]) => ({ gun, ...d })));
  if (para !== 0) await paraEkle(b, para);
  if (firmaToplam > 0) await kiralamaGuncelle(b, k, { odenen_kurus: (k.odenen_kurus ?? 0) + firmaToplam });
  if (acik.size !== (s.acik_ozellikler ?? []).length) await soforGuncelle(b, s, { acik_ozellikler: [...acik] });
}

/** Kiralama süresi doldu: araba geri verilir, şoför yeni araba verilene kadar bekler. */
async function kiralamaBitti(b: FiloBaglami, k: Satir, s: Satir | undefined) {
  await kiralamaGuncelle(b, k, { durum: "bitti", bitis_nedeni: "sure_doldu" });
  if (s && s.durum === "calisiyor") await soforGuncelle(b, s, { durum: "bekliyor", kiralama_id: null });
}

/** Şoförlü arabanın sıradaki yolculuğunu kurar; yakıt yetmezse depoyu doldurur. */
async function yolculukKur(b: FiloBaglami, k: Satir, s: Satir, bas: Date): Promise<Satir | null> {
  const model = b.modeller.get(k.model_id);
  if (!model) return null;
  const egri = tuketimEgrisi(model, b.ayar);
  const t = await teklifUret(b.db, [k.enlem, k.boylam], oyunZamani(b.baslangic, bas, b.ayar.zaman), b.ayar, egri);
  const c = hizCarpani(s, b.ayar);
  const alisa = hizlandir(t.alisa_rota, c);
  const yolculuk = hizlandir(t.yolculuk_rota, c);
  const gerekli = ((alisa.yakit_l ?? 0) + (yolculuk.yakit_l ?? 0)) * yakitCarpani(s, b.ayar);
  let yakit = Number(k.yakit_l ?? 0);
  if (yakit < gerekli) {
    const fiyat = b.ayar.yakit.fiyat_kurus[model.yakit] ?? 0;
    const tutar = Math.round((model.depo - yakit) * fiyat);
    const { data: o } = await b.db.from("oyuncular").select("para_kurus").eq("id", b.oyuncuId).single();
    if (!o || Number(o.para_kurus) < tutar) return null; // yakıt parası yok: araba bekler
    await paraEkle(b, -tutar);
    await defterEkle(b, s.id, k.id, [{ gun: gunu(b, bas), yakit: tutar }]);
    yakit = model.depo;
  }
  const alisAn = new Date(bas.getTime() + oyunDakikasiMs(alisa.sure_dk, b.ayar.zaman));
  const bitisAn = new Date(alisAn.getTime() + oyunDakikasiMs(yolculuk.sure_dk, b.ayar.zaman));
  const { data, error } = await b.db.from("sofor_yolculuklari").insert({
    oyuncu_id: b.oyuncuId,
    sofor_id: s.id,
    kiralama_id: k.id,
    yolcu_adi: t.yolcu_adi,
    alis: t.alis,
    varis: t.varis,
    alisa_rota: alisa,
    yolculuk_rota: yolculuk,
    ucret_kurus: t.ucret_kurus,
    baslangic_an: bas.toISOString(),
    alis_an: alisAn.toISOString(),
    bitis_an: bitisAn.toISOString(),
  }).select("*").single();
  if (error) {
    // Aynı anda gelen başka istek kurdu: onunkini kullan.
    const { data: var_ } = await b.db.from("sofor_yolculuklari").select("*").eq("kiralama_id", k.id)
      .eq("islendi", false).maybeSingle();
    return (var_ as Satir) ?? null;
  }
  await kiralamaGuncelle(b, k, { yakit_l: Math.max(0, yakit - gerekli) });
  return data as Satir;
}

/** Bir şoförlü arabayı şimdiye kadar ilerletir. */
async function arabayiIlerlet(b: FiloBaglami, k: Satir, s: Satir, mevcut: Satir | null): Promise<Satir | null> {
  const a = b.ayar.sofor;
  const simdi = b.simdi;
  const kiraBitis = new Date(k.bitis);
  let y = mevcut;
  for (let tur = 0; tur < 12; tur++) {
    if (y) {
      if (new Date(y.bitis_an) > simdi) return y; // sürüyor
      await yolculuguIsle(b, y, k, s);
      y = null;
      continue;
    }
    let bas = new Date(k.sonraki_is_an ?? simdi);
    if (bas >= kiraBitis || (bas > simdi && simdi >= kiraBitis)) {
      await kiralamaBitti(b, k, s);
      return null;
    }
    if (bas > simdi) return null; // sıradaki yolcuyu bekliyor
    // Uzun boşluk: rota hesaplamadan özetle, sonra şimdiden devam et.
    const ort = await ortalama(b, s);
    if (simdi.getTime() - bas.getTime() > ort.dongu * a.gercek_yolculuk_siniri) {
      const son = new Date(Math.min(simdi.getTime(), kiraBitis.getTime()));
      await ozetle(b, k, s, bas, son, ort);
      if (son >= kiraBitis) {
        await kiralamaBitti(b, k, s);
        return null;
      }
      bas = simdi;
      await kiralamaGuncelle(b, k, { sonraki_is_an: bas.toISOString() });
    }
    try {
      y = await yolculukKur(b, k, s, bas);
    } catch (e) {
      console.error("şoför yolculuğu kurulamadı", e);
      y = null;
    }
    if (!y) {
      await kiralamaGuncelle(b, k, {
        sonraki_is_an: new Date(simdi.getTime() + oyunDakikasiMs(a.yeniden_dene_dk, b.ayar.zaman)).toISOString(),
      });
      return null;
    }
  }
  return y;
}

// MARK: Gün sonu

interface RaporSatiri {
  sofor_id: string;
  ad: string;
  is_turu: string;
  gelir: number; // teslim edilen
  bizim: number; // bizim net (kira hariç: peşin ödendi)
  sofor: number; // şoföre giden (maaş ya da pay)
  ayrildi?: string;
}

/** Şoförün biten günlerini kapatır. Gün sayısından bağımsız birkaç sorgu: günler tek seferde üstlenilir,
 *  hesap bellekte yapılır, sonuçlar tek seferde yazılır. kasa: oyuncunun parası (bu istekte paylaşılır). */
async function gunleriKapat(b: FiloBaglami, s: Satir, bugun: number, rapor: Map<string, RaporSatiri>,
  kiralamalar: Map<string, Satir>, kasa: { para: number }) {
  const a = b.ayar.sofor;
  const ilk = s.son_kapanan_gun + 1;
  const sonGun = s.durum === "ayrildi" ? Math.min(s.ayrilma_gunu ?? bugun - 1, bugun - 1) : bugun - 1;
  if (sonGun < ilk) return;
  // Yolculuksuz günün de satırı olsun (maaş o gün de ödenir).
  const gunler: { gun: number }[] = [];
  for (let g = ilk; g <= sonGun; g++) gunler.push({ gun: g });
  await defterEkle(b, s.id, s.kiralama_id ?? null, gunler);
  // Günleri üstlen: aynı anda gelen başka istek aynı günü kapatamaz.
  const { data, error } = await b.db.from("sofor_gunleri").update({ kapandi: true })
    .eq("sofor_id", s.id).gte("gun", ilk).lte("gun", sonGun).eq("kapandi", false).select("*");
  if (error) throw error;
  const satirlar = ((data ?? []) as Satir[]).sort((x, y) => x.gun - y.gun);

  // Ortakta günlük kira gider sayılır: bilinmeyen kiralamalar tek sorguda.
  const eksik = [...new Set(satirlar.map((d) => d.kiralama_id).filter((id) => id && !kiralamalar.has(id)))];
  const kiralar = new Map<string, number>();
  for (const [id, k] of kiralamalar) kiralar.set(id, Number(k.gunluk_kurus ?? 0));
  if (s.is_turu === "ortak" && eksik.length) {
    const { data: kd, error: e2 } = await b.db.from("kiralamalar").select("id, gunluk_kurus").in("id", eksik);
    if (e2) throw e2;
    for (const k of (kd ?? []) as Satir[]) kiralar.set(k.id, Number(k.gunluk_kurus ?? 0));
  }

  const yaz: Satir[] = [];
  let para = 0;
  let ayrilis: { gun: number; neden: string } | null = null;
  const degisiklik: Satir = { son_kapanan_gun: sonGun };
  let zamIstegi: number | null = s.zam_istegi_kurus ?? null;
  const acik: string[] = [...(s.acik_ozellikler ?? [])];
  const satir = rapor.get(s.id) ?? { sofor_id: s.id, ad: s.ad, is_turu: s.is_turu, gelir: 0, bizim: 0, sofor: 0 };

  for (const d of satirlar) {
    const g = d.gun as number;
    const gelir = Number(d.gelir);
    const giderler = Number(d.yakit) + Number(d.hasar) + Number(d.ceza) + Number(d.firma_payi);
    satir.gelir += gelir;
    const sonuc: Satir = { sofor_id: s.id, gun: g, oyuncu_id: b.oyuncuId, kapandi: true };
    if (s.is_turu === "ortak") {
      const kira = d.kiralama_id ? kiralar.get(d.kiralama_id) ?? 0 : 0;
      const net = gelir - giderler - kira;
      const soforPayi = net > 0 ? Math.round(net * (1 - a.bizim_pay)) : 0;
      const geriGelen = gelir - soforPayi; // şoförün teslim ettiği, payı düşülmüş
      para += geriGelen;
      kasa.para += geriGelen;
      Object.assign(sonuc, { kira, maas: 0, oyuncu_payi: geriGelen - giderler, sofor_payi: soforPayi });
      satir.bizim += geriGelen - giderler;
      satir.sofor += soforPayi;
    } else {
      const maas = Number(s.maas_kurus);
      const odendi = !ayrilis && kasa.para >= maas;
      if (odendi) {
        para -= maas;
        kasa.para -= maas;
      }
      const verilen = odendi ? maas : 0;
      Object.assign(sonuc, { kira: 0, maas: verilen, oyuncu_payi: gelir - giderler - verilen, sofor_payi: verilen });
      satir.bizim += gelir - giderler - verilen;
      satir.sofor += verilen;
      if (!odendi && !ayrilis && s.durum !== "ayrildi") ayrilis = { gun: g, neden: "maas_odenmedi" };
      // Zam: Sadık olmayan maaşlı her N günde ister; cevap bekler (reddedilirse bırakır).
      if (!ayrilis && s.durum !== "ayrildi" && !(s.ozellikler ?? []).includes("sadik") && zamIstegi == null &&
        g - s.son_zam_gunu >= a.zam.her_gun) {
        const oran = 1 + aralik(Math.random, a.zam.oran[0], a.zam.oran[1]);
        zamIstegi = Math.round(maas * oran / a.maas.yuvarla_kurus) * a.maas.yuvarla_kurus;
        degisiklik.zam_istegi_kurus = zamIstegi;
        degisiklik.zam_istegi_gunu = g;
      }
    }
    // Açgözlü birkaç iş gününden sonra ortaya çıkar.
    if ((s.ozellikler ?? []).includes("acgozlu") && !acik.includes("acgozlu") &&
      g - s.ise_baslama_gunu + 1 >= a.acgozlu_acilma_gunu) {
      acik.push("acgozlu");
      degisiklik.acik_ozellikler = acik;
    }
    yaz.push(sonuc);
  }

  if (yaz.length) {
    const { error: e3 } = await b.db.from("sofor_gunleri").upsert(yaz, { onConflict: "sofor_id,gun" });
    if (e3) throw e3;
  }
  if (para !== 0) await paraEkle(b, para);
  await soforGuncelle(b, s, degisiklik);
  rapor.set(s.id, ayrilis ? { ...satir, ayrildi: ayrilis.neden } : satir);
  if (ayrilis) await ayril(b, s, ayrilis.gun, ayrilis.neden, kiralamalar);
}

/** Şoför ayrılır: arabası boşa düşer, süren yolculuğu iptal olur. */
export async function ayril(b: FiloBaglami, s: Satir, gun: number, neden: string, kiralamalar?: Map<string, Satir>) {
  if (s.kiralama_id) {
    await b.db.from("sofor_yolculuklari").update({ islendi: true, sonuc: { iptal: true } })
      .eq("kiralama_id", s.kiralama_id).eq("islendi", false);
    const k = kiralamalar?.get(s.kiralama_id);
    const degisiklik = { kullanan: "bos", sofor_id: null, sonraki_is_an: null };
    if (k) await kiralamaGuncelle(b, k, degisiklik);
    else await b.db.from("kiralamalar").update(degisiklik).eq("id", s.kiralama_id).eq("durum", "aktif");
  }
  await soforGuncelle(b, s, {
    durum: "ayrildi", kiralama_id: null, ayrilma_gunu: gun, ayrilma_nedeni: neden, zam_istegi_kurus: null,
  });
}

// MARK: Her istekte

export interface FiloDurumu {
  kiralamalar: Satir[]; // oyuncunun sürmediği aktif kiralamalar (sofor, bos)
  soforler: Satir[]; // ayrılmamış şoförler
  yolculuklar: Map<string, Satir>; // kiralama id -> süren yolculuk
  rapor: RaporSatiri[] | null; // bu istekte kapanan günler
  raporGunleri: [number, number] | null;
}

/** Şoförlü arabaları ilerletir, boştaki arabaların süresini kontrol eder, biten günleri kapatır. */
export async function filoyuIlerlet(b: FiloBaglami): Promise<FiloDurumu> {
  const bugun = gunu(b, b.simdi);
  const [kr, sr] = await Promise.all([
    b.db.from("kiralamalar").select("*").eq("oyuncu_id", b.oyuncuId).eq("durum", "aktif").neq("kullanan", "oyuncu"),
    b.db.from("soforler").select("*").eq("oyuncu_id", b.oyuncuId)
      .or(`durum.neq.ayrildi,ayrilma_gunu.gte.${bugun - 3}`),
  ]);
  if (kr.error) throw kr.error;
  if (sr.error) throw sr.error;
  const kiralamalar = (kr.data ?? []) as Satir[];
  const soforler = (sr.data ?? []) as Satir[];
  const kMap = new Map(kiralamalar.map((k) => [k.id as string, k]));
  const yolculuklar = new Map<string, Satir>();

  const soforlu = kiralamalar.filter((k) => k.kullanan === "sofor" && k.sofor_id);
  if (soforlu.length) {
    const { data, error } = await b.db.from("sofor_yolculuklari").select("*")
      .in("kiralama_id", soforlu.map((k) => k.id)).eq("islendi", false);
    if (error) throw error;
    for (const y of (data ?? []) as Satir[]) yolculuklar.set(y.kiralama_id, y);
  }

  for (const k of kiralamalar) {
    if (k.kullanan === "bos") {
      if (b.simdi > new Date(k.bitis)) await kiralamaGuncelle(b, k, { durum: "bitti", bitis_nedeni: "sure_doldu" });
      continue;
    }
    const s = soforler.find((x) => x.id === k.sofor_id && x.durum === "calisiyor");
    if (!s) {
      await kiralamaGuncelle(b, k, { kullanan: "bos", sofor_id: null });
      continue;
    }
    const y = await arabayiIlerlet(b, k, s, yolculuklar.get(k.id) ?? null);
    if (y) yolculuklar.set(k.id, y);
    else yolculuklar.delete(k.id);
  }

  const rapor = new Map<string, RaporSatiri>();
  let ilkGun = Infinity, sonGun = -Infinity;
  const kapanacak = soforler.filter((s) => {
    const son = s.durum === "ayrildi" ? Math.min(s.ayrilma_gunu ?? bugun - 1, bugun - 1) : bugun - 1;
    return son > s.son_kapanan_gun;
  });
  let kasa = { para: 0 };
  if (kapanacak.length) {
    const { data: o, error } = await b.db.from("oyuncular").select("para_kurus").eq("id", b.oyuncuId).single();
    if (error) throw error;
    kasa = { para: Number(o.para_kurus) };
  }
  for (const s of kapanacak) {
    const once = s.son_kapanan_gun;
    await gunleriKapat(b, s, bugun, rapor, kMap, kasa);
    if (s.son_kapanan_gun > once) {
      ilkGun = Math.min(ilkGun, once + 1);
      sonGun = Math.max(sonGun, s.son_kapanan_gun);
    }
  }
  return {
    kiralamalar: kiralamalar.filter((k) => k.durum === "aktif"),
    soforler: soforler.filter((s) => s.durum !== "ayrildi"),
    yolculuklar,
    rapor: rapor.size ? [...rapor.values()] : null,
    raporGunleri: rapor.size ? [ilkGun, sonGun] : null,
  };
}

/** Şoförün telefona giden özeti (haritada ve listelerde). */
export async function soforOzeti(db: SupabaseClient, s: Satir) {
  return {
    id: s.id,
    ad: s.ad,
    yas: s.yas,
    cinsiyet: s.cinsiyet,
    yuz: await yuzIdAdresi(db, s.yuz_id),
    deneyim: s.deneyim,
    is_turu: s.is_turu,
    maas_kurus: s.maas_kurus,
    ozellikler: s.acik_ozellikler ?? [],
    durum: s.durum,
    kiralama_id: s.kiralama_id,
    zam_istegi_kurus: s.zam_istegi_kurus ?? null,
    ise_baslama_gunu: s.ise_baslama_gunu,
  };
}
