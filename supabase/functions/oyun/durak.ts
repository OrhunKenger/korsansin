// Korsan durakları (13.12). Haritada yok: oyuncu telefondaki İnternet'ten (Bulsana) bulur, Mesajlar'dan
// sahibiyle konuşur, üye olur. Üyeyken durak korsan yolcuyu oyuncuya yönlendirir (komisyon alır) ve
// bildiği çevirmeleri mesajla haber verir. Her sahip ayrı bir karakter: kişiliği konuşmasına yansır.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import { bildirimEkle } from "./bildirim.ts";
import { bolge } from "./onur.ts";
import { yuzAdresi, yuzSec } from "./sofor.ts";
import { oyunDakikasiMs } from "./zaman.ts";

export interface Sahip {
  ad: string;
  lakap: string;
  cinsiyet: string;
  yas: number;
  memleket: string;
  kisilik: string;
  gecmis: string;
  yuz_no: number;
}

export interface Durak {
  id: number;
  ad: string;
  ilce: string;
  semt: string;
  buyukluk: number;
  yogunluk: number;
  guvenilirlik: number;
  komisyon: number;
  kira_gunluk_kurus: number;
  en_az_onur: number | null;
  site: string;
  ilan: string;
  sahip: Sahip;
}

export interface Uyelik {
  id: string;
  oyuncu_id: string;
  durak_id: number;
  periyot: string;
  baslangic: string;
  bitis: string;
  odenen_kurus: number;
  durum: string;
  uyari_gitti: boolean;
}

export class DurakHatasi extends Error {}

let onbellek: { liste: Map<number, Durak>; an: number } | null = null;

export async function duraklar(db: SupabaseClient): Promise<Map<number, Durak>> {
  if (!onbellek || Date.now() - onbellek.an > 300_000) {
    const { data, error } = await db.from("duraklar").select("*").order("id");
    if (error) throw error;
    onbellek = {
      liste: new Map((data ?? []).map((d) => [d.id as number, { ...d, komisyon: Number(d.komisyon) } as Durak])),
      an: Date.now(),
    };
  }
  return onbellek.liste;
}

export async function aktifUyelik(db: SupabaseClient, oyuncuId: string): Promise<Uyelik | null> {
  const { data, error } = await db.from("durak_uyelikleri").select("*")
    .eq("oyuncu_id", oyuncuId).eq("durum", "aktif").maybeSingle();
  if (error) throw error;
  return data as Uyelik | null;
}

/** Kirasız durakta üyelik süresizdir (sadece komisyon). */
export const kirasiz = (d: Durak) => d.kira_gunluk_kurus === 0;

export function kiralar(d: Durak, ayar: Ayarlar) {
  return Object.entries(ayar.durak.periyotlar).map(([id, p]) => ({
    id, ad: p.ad, gun: p.gun, kurus: d.kira_gunluk_kurus * p.carpan,
  }));
}

// MARK: Bulsana araması

const kucuk = (s: string) => s.toLocaleLowerCase("tr-TR");
// Her durakla eşleşen genel kelimeler.
const GENEL = ["korsan", "taksi", "durak", "durağı", "durağ", "şoför", "sofor", "araçlı", "aracli", "iş", "ilan",
  "istanbul", "araç", "arac", "taxi", "dolmuş", "transfer"];

function sonuc(d: Durak) {
  const kendiSitesi = !d.site.startsWith("ilanbul.com");
  return {
    durak_id: d.id,
    baslik: kendiSitesi ? `${d.ad} · ${d.semt} Transfer` : `Araçlı şoför aranıyor · ${d.ad}`,
    site: d.site,
    ozet: d.ilan.length > 150 ? `${d.ilan.slice(0, 147).trimEnd()}…` : d.ilan,
  };
}

/** Bulsana: ilçe, semt, memleket ya da durak adıyla arar. Genel kelimeler ("korsan taksi") hepsini getirir. */
export async function ara(db: SupabaseClient, sorgu: string, ayar: Ayarlar) {
  const liste = [...(await duraklar(db)).values()];
  const kelimeler = kucuk(sorgu).split(/[^\p{L}\p{N}]+/u).filter((k) => k.length >= 2);
  const ozel = kelimeler.filter((k) => !GENEL.some((g) => g.startsWith(k) || k.startsWith(g)));
  if (!kelimeler.length) return { sorgu, sonuclar: [] };
  let bulunan: Durak[];
  if (!ozel.length) {
    bulunan = [...liste].sort((a, b) => b.yogunluk + b.buyukluk - (a.yogunluk + a.buyukluk) || a.id - b.id);
  } else {
    const puanla = (d: Durak) => {
      const alanlar = [d.ad, d.ilce, d.semt, d.sahip.memleket, d.sahip.lakap].map(kucuk);
      return ozel.reduce((t, k) => t + (alanlar.some((a) => a.includes(k)) ? 1 : 0), 0);
    };
    bulunan = liste.map((d) => ({ d, p: puanla(d) })).filter((x) => x.p > 0)
      .sort((a, b) => b.p - a.p || b.d.yogunluk - a.d.yogunluk).map((x) => x.d);
  }
  return { sorgu, sonuclar: bulunan.slice(0, ayar.durak.arama_sonuc).map(sonuc) };
}

// MARK: Durak sayfası

export async function sayfa(db: SupabaseClient, d: Durak, uyelik: Uyelik | null, ayar: Ayarlar) {
  const yuz = await yuzSec(db, { cinsiyet: d.sahip.cinsiyet, yas: d.sahip.yas, yuz_no: d.sahip.yuz_no });
  return {
    id: d.id,
    ad: d.ad,
    ilce: d.ilce,
    semt: d.semt,
    site: d.site,
    ilan: d.ilan,
    buyukluk: d.buyukluk,
    yogunluk: d.yogunluk,
    guvenilirlik: d.guvenilirlik,
    komisyon: d.komisyon,
    kirasiz: kirasiz(d),
    kiralar: kirasiz(d) ? [] : kiralar(d, ayar),
    en_az_onur: d.en_az_onur,
    en_az_onur_bolge: d.en_az_onur == null ? null : bolge(d.en_az_onur, ayar).ad,
    sahip: {
      ad: d.sahip.ad,
      lakap: d.sahip.lakap,
      yas: d.sahip.yas,
      memleket: d.sahip.memleket,
      kisilik: d.sahip.kisilik,
      gecmis: d.sahip.gecmis,
      yuz: yuz ? yuzAdresi(yuz.dosya) : null,
    },
    uye: uyelik?.durak_id === d.id,
  };
}

// MARK: Sahibin konuşması (kişiliğe göre)

type Kalip = Record<string, string[]>;

const SELAM: Kalip = {
  babacan: ["Selamünaleyküm kardeşim, hoş geldin. {semt} durağı burası, ne lazım?"],
  sert: ["Buyur. Kısa konuşalım, işim çok."],
  kurnaz: ["Hoş geldin. İş arıyorsun herhalde, doğru yere yazdın."],
  şakacı: ["Ooo yeni yüz! Hoş geldin, çay koyayım mı?"],
  sakin: ["Merhaba, hoş geldin. Nasıl yardımcı olayım?"],
  geveze: ["Merhaba merhaba! İyi ki yazdın, biz de tam adam arıyorduk. Valla bu aralar iş çok, anlatayım mı?"],
};
const KATILDI: Kalip = {
  babacan: ["Hayırlı olsun evlat. Yolcu geldikçe sana yönlendiriyorum, polis duyarsam hemen yazarım."],
  sert: ["Tamam. Yolcuyu yönlendiririm. Durağın adını kirletme."],
  kurnaz: ["Anlaştık. Sen kazan, ben kazanayım. Çevirme duyarsam haber veririm."],
  şakacı: ["Aramıza hoş geldin! Yolcular sende, çaylar bende. Polisi duyarsam ilk sana yazarım."],
  sakin: ["Hayırlı olsun. Yolcu geldikçe yönlendiririm, çevirme olursa haber veririm."],
  geveze: ["Hayırlı olsun! Bak şimdi, yolcu gelince sana atıyorum, polis nerede kuruyor duyarsam onu da yazarım, bizim çocuklar her yeri bilir."],
};
const UZATILDI: Kalip = {
  babacan: ["Tamamdır evlat, devam."], sert: ["Uzattım."], kurnaz: ["İyi ettin, işler açılıyor."],
  şakacı: ["Bizi bırakamazsın zaten!"], sakin: ["Uzattım, hayırlı olsun."], geveze: ["Uzattım uzattım, iyi ki devam ediyorsun, senin gibi adam az."],
};
const AYRILDI: Kalip = {
  babacan: ["Yolun açık olsun evlat, kapımız her zaman açık."], sert: ["Peki."],
  kurnaz: ["Bilirsin, dönersen yer var."], şakacı: ["Gidiyor musun? Çaylar sensiz soğur."],
  sakin: ["Yolun açık olsun."], geveze: ["Ah be, tam alışmıştık. Neyse, dönmek istersen yaz, beklerim."],
};
const RED_ONUR: Kalip = {
  babacan: ["Kusura bakma evlat, senin hakkında laf çok. Burada temiz çalışırız."],
  sert: ["Seni almam. Adın çıkmış."],
  kurnaz: ["Senin adın biraz kirli, şimdilik olmaz."],
  şakacı: ["Valla seni severim ama müşteriler duymuş, olmaz."],
  sakin: ["Kusura bakma, şu an seni alamam."],
  geveze: ["Bak, sana bir şey diyeceğim, kızma ama senin hakkında çok laf duydum, burada olmaz."],
};
const PARA_YOK: Kalip = {
  babacan: ["Önce kirayı denkleştir evlat, sonra konuşuruz."], sert: ["Para yoksa olmaz."],
  kurnaz: ["Cebin boş galiba. Kirayı bul, gel."], şakacı: ["Kira olmadan çay bile yok!"],
  sakin: ["Kiran yetmiyor, biraz biriktir."], geveze: ["Valla kira lazım, kira olmadan ben de dönemem, sen biraz biriktir gel."],
};
const UYARI: Kalip = {
  babacan: ["Evlat, kiranın bitmesine {kalan} kaldı. Devam edeceksen haber ver."],
  sert: ["Kiranın bitmesine {kalan} kaldı."],
  kurnaz: ["Kiran bitiyor, uzatırsan işler devam."],
  şakacı: ["Kiran bitiyor, çaylar da bitiyor!"],
  sakin: ["Kiranın bitmesine {kalan} kaldı."],
  geveze: ["Haber vereyim dedim, kiranın bitmesine {kalan} kaldı, uzatacaksan şimdiden yaz."],
};
const BITTI: Kalip = {
  babacan: ["Kiran bitti evlat, yolcu yönlendirmeyi durdurdum. Devam edeceksen yaz."],
  sert: ["Kiran bitti. Yolcu yok artık."],
  kurnaz: ["Kiran bitti. Uzatmazsan yolcuyu başkasına veririm."],
  şakacı: ["Kiran bitti, sen de bittin mi?"],
  sakin: ["Kiran bitti. Devam etmek istersen yaz."],
  geveze: ["Kiran bitti, ben de yolcuları kesmek zorunda kaldım, kusura bakma, devam edeceksen hemen yaz."],
};
const HABER: Kalip = {
  babacan: ["Dikkat evlat, çevirme var: {nokta}. {saat} saatine kadar oradan geçme."],
  sert: ["Çevirme: {nokta}. {saat} saatine kadar."],
  kurnaz: ["Bizim çocuklar gördü, çevirme var: {nokta}. {saat} saatine kadar uzak dur."],
  şakacı: ["Mavi ışıklar yanmış: {nokta}. {saat} saatine kadar oradan geçersen kendin bilirsin!"],
  sakin: ["Çevirme var: {nokta}. {saat} saatine kadar dikkat."],
  geveze: ["Haber geldi, çevirme kurmuşlar: {nokta}. {saat} saatine kadar oradan geçme, geçen hafta iki kişiyi aldılar."],
};
const HUZUR: Kalip = {
  babacan: ["Bu gece Huzur uygulaması var evlat. 20.30'dan sonra her yer polis, dikkatli ol."],
  sert: ["Bu gece Huzur uygulaması. Dikkat."],
  kurnaz: ["Bu gece Huzur var. Akıllı olan bu gece az çıkar."],
  şakacı: ["Bu gece Huzur uygulaması var, polisler gece mesaisinde!"],
  sakin: ["Bu gece Huzur uygulaması var, dikkatli ol."],
  geveze: ["Bu gece Huzur uygulaması varmış, bütün şehirde noktalar kuracaklar, 20.30'dan sonra çok dikkat et."],
};
const YAKALANDIN: Kalip = {
  babacan: ["Duydum evlat, geçmiş olsun. Moralini bozma, yeni araba bulunca yolcun hazır."],
  sert: ["Duydum. Dikkat et."],
  kurnaz: ["Yakalanmışsın. Bir dahakine benim dediğim yollardan git."],
  şakacı: ["Geçmiş olsun! Polisle tanışmışsın."],
  sakin: ["Geçmiş olsun. Yeni araba bulunca devam."],
  geveze: ["Duydum duydum, çok üzüldüm, bu işin cilvesi, yeni araba bulunca yine yazarım sana."],
};
const SARTLAR: Kalip = {
  babacan: ["{sart} Yolcuyu ben yönlendiririm, polisi duyarsam haber veririm."],
  sert: ["{sart} Gerisi bende."],
  kurnaz: ["{sart} Akıllı olursan çok kazanırsın."],
  şakacı: ["{sart} Bir de çay bedava!"],
  sakin: ["{sart} Çevirmeleri de haber veririz."],
  geveze: ["{sart} Yolcuyu ben atarım, polis nerede kurmuş duyarsam onu da atarım, bizim çocuklar her yeri bilir."],
};

function soyle(k: Kalip, d: Durak, degerler: Record<string, string> = {}): string {
  const liste = k[d.sahip.kisilik] ?? k.sakin;
  let s = liste[Math.floor(Math.random() * liste.length)];
  for (const [a, v] of Object.entries({ semt: d.semt, ad: d.ad, ...degerler })) s = s.replaceAll(`{${a}}`, v);
  return s;
}

const tl = (kurus: number) => `${Math.round(kurus / 100).toLocaleString("tr-TR")} TL`;

function sartMetni(d: Durak, ayar: Ayarlar): string {
  const k = Math.round(d.komisyon * 100);
  if (kirasiz(d)) return `Kira yok. Kazançtan yüzde ${k} bizim.`;
  const [g, h, a] = kiralar(d, ayar);
  return `Kira günlük ${tl(g.kurus)}, haftalık ${tl(h.kurus)}, aylık ${tl(a.kurus)}. Kazançtan yüzde ${k} bizim.`;
}

// MARK: Mesajlar

export async function mesajYaz(
  db: SupabaseClient, oyuncuId: string, d: Durak, kimden: "sahip" | "oyuncu", metin: string, an = new Date(),
  bildir = false,
) {
  const { error } = await db.from("mesajlar").insert({
    oyuncu_id: oyuncuId, durak_id: d.id, kimden, metin, an: an.toISOString(), okundu: kimden === "oyuncu",
  });
  if (error) throw error;
  if (bildir && kimden === "sahip") {
    await bildirimEkle(db, oyuncuId, {
      tur: "mesaj", gonderen: d.sahip.lakap, metin, veri: { durak_id: d.id }, an,
    });
  }
}

/** Sohbet listesi: konuşulan her durak, son mesajı ve okunmamış sayısıyla. */
export async function sohbetler(db: SupabaseClient, oyuncuId: string, uyelik: Uyelik | null) {
  const { data, error } = await db.from("mesajlar").select("durak_id, an, kimden, metin, okundu")
    .eq("oyuncu_id", oyuncuId).order("id", { ascending: false }).limit(500);
  if (error) throw error;
  const liste = await duraklar(db);
  const gruplar = new Map<number, { son: typeof data[number]; okunmamis: number }>();
  for (const m of data ?? []) {
    const g = gruplar.get(m.durak_id);
    if (!g) gruplar.set(m.durak_id, { son: m, okunmamis: !m.okundu && m.kimden === "sahip" ? 1 : 0 });
    else if (!m.okundu && m.kimden === "sahip") g.okunmamis++;
  }
  return {
    sohbetler: await Promise.all([...gruplar.entries()].map(async ([id, g]) => {
      const d = liste.get(id)!;
      const yuz = await yuzSec(db, { cinsiyet: d.sahip.cinsiyet, yas: d.sahip.yas, yuz_no: d.sahip.yuz_no });
      return {
        durak_id: id,
        durak: d.ad,
        lakap: d.sahip.lakap,
        yuz: yuz ? yuzAdresi(yuz.dosya) : null,
        son_mesaj: g.son.metin,
        son_an: g.son.an,
        okunmamis: g.okunmamis,
        uye: uyelik?.durak_id === id,
      };
    })),
  };
}

export async function okunmamisSayisi(db: SupabaseClient, oyuncuId: string): Promise<number> {
  const { count, error } = await db.from("mesajlar").select("id", { count: "exact", head: true })
    .eq("oyuncu_id", oyuncuId).eq("kimden", "sahip").eq("okundu", false);
  if (error) throw error;
  return count ?? 0;
}

/** Bir durakla sohbet: ilk açılışta sahip selam verir; okunmamışlar okunur. Hazır cevaplarla döner. */
export async function sohbet(
  db: SupabaseClient, oyuncuId: string, d: Durak, uyelik: Uyelik | null, ayar: Ayarlar, simdi: Date,
) {
  let { data, error } = await db.from("mesajlar").select("id, an, kimden, metin")
    .eq("oyuncu_id", oyuncuId).eq("durak_id", d.id).order("id", { ascending: true }).limit(300);
  if (error) throw error;
  if (!data?.length) {
    await mesajYaz(db, oyuncuId, d, "sahip", soyle(SELAM, d), simdi);
    ({ data, error } = await db.from("mesajlar").select("id, an, kimden, metin")
      .eq("oyuncu_id", oyuncuId).eq("durak_id", d.id).order("id", { ascending: true }));
    if (error) throw error;
  }
  await db.from("mesajlar").update({ okundu: true }).eq("oyuncu_id", oyuncuId).eq("durak_id", d.id)
    .eq("okundu", false);
  const benim = uyelik?.durak_id === d.id;
  const p = await sayfa(db, d, uyelik, ayar);
  const eylemler: { id: string; metin: string; periyot?: string; kurus?: number }[] = [];
  if (!benim) {
    eylemler.push({ id: "sartlar", metin: "Şartlar ne?" });
    if (kirasiz(d)) eylemler.push({ id: "katil", metin: "Katılmak istiyorum", kurus: 0 });
    else for (const k of kiralar(d, ayar)) eylemler.push({ id: "katil", metin: `${k.ad} katıl`, periyot: k.id, kurus: k.kurus });
  } else {
    if (!kirasiz(d)) for (const k of kiralar(d, ayar)) eylemler.push({ id: "uzat", metin: `${k.ad} uzat`, periyot: k.id, kurus: k.kurus });
    eylemler.push({ id: "ayril", metin: "Duraktan ayrıl" });
  }
  return {
    durak: p,
    mesajlar: data ?? [],
    eylemler,
    uyelik: benim && uyelik ? { periyot: uyelik.periyot, bitis: kirasiz(d) ? null : uyelik.bitis } : null,
    baska_durak: uyelik && !benim ? (await duraklar(db)).get(uyelik.durak_id)?.ad ?? null : null,
  };
}

/** Hazır cevap: oyuncunun mesajı yazılır, sahip cevap verir, gerekirse üyelik değişir. Para değişimi döner. */
export async function eylem(
  db: SupabaseClient, oyuncu: { id: string; para_kurus: number; onur: number }, d: Durak, uyelik: Uyelik | null,
  e: { id: string; periyot?: string }, ayar: Ayarlar, simdi: Date,
): Promise<{ para_degisim: number; uyelik_degisti: boolean }> {
  const an = simdi;
  const sonra = new Date(simdi.getTime() + 1000); // sahibin cevabı oyuncunun mesajından sonra sıralansın
  const periyot = e.periyot ? ayar.durak.periyotlar[e.periyot] : undefined;
  switch (e.id) {
    case "sartlar":
      await mesajYaz(db, oyuncu.id, d, "oyuncu", "Şartlar ne?", an);
      await mesajYaz(db, oyuncu.id, d, "sahip", soyle(SARTLAR, d, { sart: sartMetni(d, ayar) }), sonra);
      return { para_degisim: 0, uyelik_degisti: false };
    case "katil": {
      if (uyelik?.durak_id === d.id) throw new DurakHatasi("Zaten bu durağın üyesisin.");
      if (!kirasiz(d) && !periyot) throw new DurakHatasi("Süre seç.");
      const tutar = kirasiz(d) ? 0 : d.kira_gunluk_kurus * periyot!.carpan;
      await mesajYaz(db, oyuncu.id, d, "oyuncu",
        kirasiz(d) ? "Katılmak istiyorum." : `Katılmak istiyorum, ${periyot!.ad.toLocaleLowerCase("tr-TR")} olsun.`, an);
      if (d.en_az_onur != null && oyuncu.onur < d.en_az_onur) {
        await mesajYaz(db, oyuncu.id, d, "sahip", soyle(RED_ONUR, d), sonra);
        return { para_degisim: 0, uyelik_degisti: false };
      }
      if (tutar > oyuncu.para_kurus) {
        await mesajYaz(db, oyuncu.id, d, "sahip", soyle(PARA_YOK, d), sonra);
        return { para_degisim: 0, uyelik_degisti: false };
      }
      // Başka durağa bağlıysa oradan ayrılır (kalan kira yanar).
      if (uyelik) await ayril(db, oyuncu.id, uyelik, simdi, true);
      const gun = kirasiz(d) ? 3650 : periyot!.gun;
      const { error } = await db.from("durak_uyelikleri").insert({
        oyuncu_id: oyuncu.id,
        durak_id: d.id,
        periyot: kirasiz(d) ? "kirasiz" : e.periyot,
        baslangic: simdi.toISOString(),
        bitis: new Date(simdi.getTime() + oyunDakikasiMs(gun * 1440, ayar.zaman)).toISOString(),
        odenen_kurus: tutar,
      });
      if (error) throw error;
      await mesajYaz(db, oyuncu.id, d, "sahip", soyle(KATILDI, d), sonra);
      return { para_degisim: -tutar, uyelik_degisti: true };
    }
    case "uzat": {
      if (uyelik?.durak_id !== d.id) throw new DurakHatasi("Bu durağın üyesi değilsin.");
      if (kirasiz(d) || !periyot) throw new DurakHatasi("Süre seç.");
      const tutar = d.kira_gunluk_kurus * periyot.carpan;
      await mesajYaz(db, oyuncu.id, d, "oyuncu", `Kiramı ${periyot.ad.toLocaleLowerCase("tr-TR")} uzatalım.`, an);
      if (tutar > oyuncu.para_kurus) {
        await mesajYaz(db, oyuncu.id, d, "sahip", soyle(PARA_YOK, d), sonra);
        return { para_degisim: 0, uyelik_degisti: false };
      }
      const { error } = await db.from("durak_uyelikleri").update({
        bitis: new Date(new Date(uyelik.bitis).getTime() + oyunDakikasiMs(periyot.gun * 1440, ayar.zaman)).toISOString(),
        odenen_kurus: uyelik.odenen_kurus + tutar,
        periyot: e.periyot,
        uyari_gitti: false,
      }).eq("id", uyelik.id).eq("durum", "aktif");
      if (error) throw error;
      await mesajYaz(db, oyuncu.id, d, "sahip", soyle(UZATILDI, d), sonra);
      return { para_degisim: -tutar, uyelik_degisti: true };
    }
    case "ayril": {
      if (uyelik?.durak_id !== d.id) throw new DurakHatasi("Bu durağın üyesi değilsin.");
      await mesajYaz(db, oyuncu.id, d, "oyuncu", "Ayrılmak istiyorum.", an);
      await ayril(db, oyuncu.id, uyelik, sonra, false);
      return { para_degisim: 0, uyelik_degisti: true };
    }
    default:
      throw new DurakHatasi("Bilinmeyen istek.");
  }
}

/** Üyeliği bitirir; sahip vedalaşır. baskaDurak: başka durağa geçerken (bildirim olarak gelir). */
async function ayril(db: SupabaseClient, oyuncuId: string, u: Uyelik, an: Date, baskaDurak: boolean) {
  const { error } = await db.from("durak_uyelikleri").update({ durum: "ayrildi" }).eq("id", u.id).eq("durum", "aktif");
  if (error) throw error;
  const d = (await duraklar(db)).get(u.durak_id);
  if (d) await mesajYaz(db, oyuncuId, d, "sahip", soyle(AYRILDI, d), an, baskaDurak);
}

// MARK: Zamanla gelenler (her istekte)

/** Kira bitimi ve uyarısı. Üyelik bittiyse null döner. */
export async function uyelikIsle(
  db: SupabaseClient, oyuncuId: string, u: Uyelik | null, ayar: Ayarlar, simdi: Date,
): Promise<Uyelik | null> {
  if (!u) return null;
  const d = (await duraklar(db)).get(u.durak_id);
  if (!d) return u;
  const bitis = new Date(u.bitis);
  if (bitis <= simdi) {
    const { error } = await db.from("durak_uyelikleri").update({ durum: "bitti" }).eq("id", u.id).eq("durum", "aktif");
    if (error) throw error;
    await mesajYaz(db, oyuncuId, d, "sahip", soyle(BITTI, d), bitis, true);
    return null;
  }
  const uyariAni = new Date(bitis.getTime() - oyunDakikasiMs(ayar.durak.uyari_dk, ayar.zaman));
  if (!u.uyari_gitti && !kirasiz(d) && uyariAni <= simdi) {
    const { data, error } = await db.from("durak_uyelikleri").update({ uyari_gitti: true })
      .eq("id", u.id).eq("uyari_gitti", false).select("*").maybeSingle();
    if (error) throw error;
    if (data) {
      const kalan = ayar.durak.uyari_dk >= 60 ? `${Math.round(ayar.durak.uyari_dk / 60)} saat` : `${ayar.durak.uyari_dk} dakika`;
      await mesajYaz(db, oyuncuId, d, "sahip", soyle(UYARI, d, { kalan }), uyariAni, true);
      return data as Uyelik;
    }
  }
  return u;
}

/** Bir sonraki üyelik olayı (uyarı ya da bitiş): telefon o an yeniler. */
export function uyelikSonrakiAn(u: Uyelik | null, d: Durak | undefined, ayar: Ayarlar): number | null {
  if (!u || !d) return null;
  const bitis = new Date(u.bitis).getTime();
  if (!u.uyari_gitti && !kirasiz(d)) return bitis - oyunDakikasiMs(ayar.durak.uyari_dk, ayar.zaman);
  return bitis;
}

export async function haberVer(db: SupabaseClient, oyuncuId: string, d: Durak, nokta: string, saat: string, an: Date) {
  await mesajYaz(db, oyuncuId, d, "sahip", soyle(HABER, d, { nokta, saat }), an, true);
}

export async function huzurHaberi(db: SupabaseClient, oyuncuId: string, d: Durak, an: Date) {
  await mesajYaz(db, oyuncuId, d, "sahip", soyle(HUZUR, d), an, true);
}

export async function gecmisOlsun(db: SupabaseClient, oyuncuId: string, d: Durak, an: Date) {
  await mesajYaz(db, oyuncuId, d, "sahip", soyle(YAKALANDIN, d), an, true);
}
