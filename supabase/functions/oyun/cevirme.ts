// Çevirme (13.12). Her oyuncunun her oyun günü kendine özel çevirmeleri olur (tohumlu: aynı gün hep aynı).
// Gerçek saat düzeni (KARARLAR → Polis): 07-10 ve 15-19 köprü/gişe/ana yol, havalimanı girişleri, ilçe
// puanına göre sokak çevirmeleri, Cuma-Cumartesi gecesi alkol noktaları, bazı geceler Huzur uygulaması,
// her yolculukta küçük bir ihtimalle gezici sivil ekip (kimse bilmez).
//
// Akış: yolculuğun her ayağında (yolcuya gidiş: kabulde, yolcuyla gidiş: yolcu alınınca) rotanın geçtiği
// çevirmeler bulunur, araba her birinde yavaşlar, durdurma kurası o an çekilir. Zamanı gelince işlenir.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import type { Durak } from "./durak.ts";
import { aralik, karistir, rastgele, tamAralik } from "./kiralama.ts";
import { polisCarpani } from "./onur.ts";
import { type Nokta, parcayaUzaklik, type Rota } from "./rota.ts";
import { metinTohum } from "./sofor.ts";

export interface HavuzNoktasi {
  id: number;
  tur: string; // kopru | gise | anayol | havalimani | sokak
  ad: string;
  ilce: string;
  enlem: number;
  boylam: number;
}

export interface Cevirme {
  id: string; // "<gün>-<sıra>"
  tur: string; // kopru | gise | anayol | havalimani | sokak | alkol | huzur
  ad: string;
  ilce: string;
  enlem: number;
  boylam: number;
  bas_dk: number; // oyun dakikası (ilk gün 00:00'dan)
  bit_dk: number;
}

export interface Gecis {
  id: string; // çevirme id'si ya da "sivil"
  tur: string;
  ad: string;
  ilce: string;
  enlem: number;
  boylam: number;
  dk: number; // ayağın başından oyun dakikası (araba noktaya bu an varır)
  parca: number; // rotanın kaçıncı parçasında
  bilinen: boolean;
  durdur: boolean;
  islendi: boolean;
}

export interface Durdurma {
  gecis_id: string;
  an: string; // gerçek an (durdurulduğu an)
  tur: string;
  ad: string;
  enlem: number;
  boylam: number;
  polis_istedi: number | null; // polis rüşvet isterse tutar
  sorgu: { sorular: { soru: string; secenekler: string[]; dogru: number }[] } | null;
}

export interface CevirmeKaydi {
  uyari?: { ad: string; asama: string }[];
  dolas?: { alisa_rota?: Rota; yolculuk_rota?: Rota; ek_dk: number } | null;
  dolasildi?: boolean;
  alisa?: Gecis[];
  yolculuk?: Gecis[];
  durdurma?: Durdurma | null;
}

// MARK: Havuz

let havuzOnbellek: HavuzNoktasi[] | null = null;

export async function havuz(db: SupabaseClient): Promise<HavuzNoktasi[]> {
  if (!havuzOnbellek) {
    const { data, error } = await db.from("cevirme_noktalari").select("*").order("id").limit(5000);
    if (error) throw error;
    havuzOnbellek = (data ?? []) as HavuzNoktasi[];
  }
  return havuzOnbellek;
}

/** Ağırlıklı, tekrarsız seçim. */
function sec<T>(r: () => number, liste: T[], sayi: number, agirlik: (x: T) => number = () => 1): T[] {
  const kalan = [...liste];
  const sonuc: T[] = [];
  while (sonuc.length < sayi && kalan.length) {
    const toplam = kalan.reduce((t, x) => t + agirlik(x), 0);
    if (toplam <= 0) break;
    let k = r() * toplam;
    let i = 0;
    for (; i < kalan.length - 1; i++) if ((k -= agirlik(kalan[i])) <= 0) break;
    sonuc.push(kalan.splice(i, 1)[0]);
  }
  return sonuc;
}

// MARK: Günün çevirmeleri

/** Oyuncunun o oyun günündeki çevirmeleri. haftaninGunu: o günün haftanın günü (0 = Pzt). */
export function gununCevirmeleri(
  oyuncuId: string, gun: number, haftaninGunu: number, h: HavuzNoktasi[], ayar: Ayarlar,
): Cevirme[] {
  const a = ayar.cevirme;
  const r = rastgele(karistir(metinTohum(oyuncuId), gun, 7919));
  const gunBasi = (gun - 1) * 1440;
  const sonuc: Cevirme[] = [];
  const ekle = (n: HavuzNoktasi, tur: string, basSaat: number, bitSaat: number) =>
    sonuc.push({
      id: `${gun}-${sonuc.length}`, tur, ad: n.ad, ilce: n.ilce, enlem: n.enlem, boylam: n.boylam,
      bas_dk: gunBasi + Math.round(basSaat * 60), bit_dk: gunBasi + Math.round(bitSaat * 60),
    });
  const pencere = (bas: number, bit: number, sure: [number, number]) => {
    const s = Math.min(bit - bas, aralik(r, sure[0], sure[1]));
    const b = bas + r() * (bit - bas - s);
    return [b, b + s];
  };
  const ilcePuani = (n: HavuzNoktasi) => (a.ilce_puani[n.ilce] ?? 1) ** 2;

  // Trafik saatleri: köprü, gişe, ana yol.
  const yollar = h.filter((n) => n.tur === "kopru" || n.tur === "gise" || n.tur === "anayol");
  for (const [bas, bit] of a.trafik_pencereleri) {
    for (const n of sec(r, yollar, tamAralik(r, a.trafik_nokta[0], a.trafik_nokta[1]))) {
      const [b, s] = pencere(bas, bit, a.trafik_sure_saat);
      ekle(n, n.tur, b, s);
    }
  }
  // Havalimanı girişi.
  if (r() < a.havalimani_ihtimal) {
    for (const n of sec(r, h.filter((n) => n.tur === "havalimani"), 1)) {
      const [b, s] = pencere(8, 23, a.havalimani_sure_saat);
      ekle(n, "havalimani", b, s);
    }
  }
  // Sokak çevirmeleri: ilçe puanı yüksek yerlerde daha sık.
  const sokaklar = h.filter((n) => n.tur === "sokak");
  for (const n of sec(r, sokaklar, tamAralik(r, a.sokak_nokta[0], a.sokak_nokta[1]), ilcePuani)) {
    const [b, s] = pencere(a.sokak_saatler[0], a.sokak_saatler[1] + 3, a.sokak_sure_saat);
    ekle(n, "sokak", b, s);
  }
  // Cuma ve Cumartesi gecesi alkol noktaları.
  if (a.alkol.gunler.includes(haftaninGunu)) {
    const yerler = sokaklar.filter((n) => a.alkol.ilceler.includes(n.ilce));
    for (const n of sec(r, yerler, tamAralik(r, a.alkol.nokta[0], a.alkol.nokta[1]))) {
      ekle(n, "alkol", a.alkol.bas, a.alkol.bit);
    }
  }
  // Huzur gecesi: şehrin her yerinde çok sayıda nokta.
  if (r() < a.huzur.ihtimal) {
    const yerler = h.filter((n) => n.tur === "sokak" || n.tur === "anayol");
    for (const n of sec(r, yerler, tamAralik(r, a.huzur.nokta[0], a.huzur.nokta[1]), ilcePuani)) {
      ekle(n, "huzur", a.huzur.bas, a.huzur.bit);
    }
  }
  return sonuc;
}

/** Verilen oyun dakikası aralığına değen bütün çevirmeler (dünden taşanlar dahil). */
export function aralikCevirmeleri(
  oyuncuId: string, basDk: number, bitDk: number, gunHaftasi: (gun: number) => number, h: HavuzNoktasi[],
  ayar: Ayarlar,
): Cevirme[] {
  // Gün numarası 1'den başlar; dünün gece yarısını geçen çevirmeleri de bugüne taşar.
  const ilk = Math.floor(basDk / 1440), son = Math.floor(bitDk / 1440) + 1;
  const sonuc: Cevirme[] = [];
  for (let g = Math.max(1, ilk); g <= son; g++) {
    for (const c of gununCevirmeleri(oyuncuId, g, gunHaftasi(g), h, ayar)) {
      if (c.bit_dk > basDk && c.bas_dk < bitDk) sonuc.push(c);
    }
  }
  return sonuc;
}

/** Durak bu çevirmeyi biliyor mu (oyuncu, durak ve çevirmeye göre hep aynı cevap). */
export function bilinirMi(c: Cevirme, d: Durak | null | undefined, oyuncuId: string, ayar: Ayarlar): boolean {
  if (!d) return false;
  const b = ayar.durak.bilgi;
  const p = (b.buyukluk[d.buyukluk - 1] ?? b.buyukluk[0]) * (c.ilce === d.ilce ? 1 : b.baska_ilce) *
    (b.guvenilirlik[d.guvenilirlik - 1] ?? 1);
  return rastgele(karistir(metinTohum(oyuncuId), metinTohum(c.id), d.id))() < p;
}

/** Haritada görünen çevirmeler: durağın bildiği, açılmasına az kalmış ya da açık olanlar. */
export function gorunurler(cs: Cevirme[], d: Durak | null | undefined, oyuncuId: string, simdiDk: number,
  ayar: Ayarlar): Cevirme[] {
  return cs.filter((c) =>
    c.bas_dk - ayar.cevirme.haber_onceden_dk <= simdiDk && simdiDk < c.bit_dk && bilinirMi(c, d, oyuncuId, ayar)
  );
}

// MARK: Rotadaki geçişler

/** Rotanın geçtiği çevirmeler: nokta rotaya yarıçap kadar yakın ve araba oradan geçtiği an çevirme açık.
 *  basDk: rotanın başladığı oyun dakikası. bilinenler: haritada görünen çevirmelerin id'leri. */
export function gecisleriBul(rota: Rota, basDk: number, cs: Cevirme[], bilinenler: Set<string>, ayar: Ayarlar): Gecis[] {
  const n = rota.noktalar, s = rota.sureler;
  if (n.length < 2 || !cs.length) return [];
  const yaricap = ayar.cevirme.yaricap_m;
  // Hızlı eleme: rotanın kutusu (+ yarıçap).
  const pay = yaricap / 111_000 * 1.5;
  let e0 = Infinity, e1 = -Infinity, b0 = Infinity, b1 = -Infinity;
  for (const [e, b] of n) {
    e0 = Math.min(e0, e), e1 = Math.max(e1, e), b0 = Math.min(b0, b), b1 = Math.max(b1, b);
  }
  const birikim: number[] = [0];
  for (let i = 0; i < s.length; i++) birikim.push(birikim[i] + (s[i] ?? 0));

  const sonuc: Gecis[] = [];
  for (const c of cs) {
    if (c.enlem < e0 - pay || c.enlem > e1 + pay || c.boylam < b0 - pay * 1.4 || c.boylam > b1 + pay * 1.4) continue;
    const p: Nokta = [c.enlem, c.boylam];
    let en = { m: Infinity, oran: 0, i: -1 };
    for (let i = 0; i + 1 < n.length; i++) {
      const u = parcayaUzaklik(p, n[i], n[i + 1]);
      if (u.m < en.m) en = { ...u, i };
    }
    if (en.m > yaricap) continue;
    const dk = birikim[en.i] + en.oran * (s[en.i] ?? 0);
    const an = basDk + dk;
    if (an < c.bas_dk || an >= c.bit_dk) continue;
    sonuc.push({
      id: c.id, tur: c.tur, ad: c.ad, ilce: c.ilce, enlem: c.enlem, boylam: c.boylam, dk, parca: en.i,
      bilinen: bilinenler.has(c.id), durdur: false, islendi: false,
    });
  }
  return sonuc.sort((a, b) => a.dk - b.dk);
}

/** Yolcuyla yolculukta gezici sivil ekip: küçük bir ihtimalle rotanın ortalarında bir yerde. */
export function sivilEkip(rota: Rota, ayar: Ayarlar, r: () => number = Math.random): Gecis | null {
  const n = rota.noktalar;
  if (n.length < 4 || r() >= ayar.cevirme.sivil_ihtimal) return null;
  const hedef = rota.sure_dk * (0.3 + r() * 0.5);
  let t = 0;
  for (let i = 0; i < rota.sureler.length; i++) {
    if (t + rota.sureler[i] >= hedef) {
      const [e, b] = n[i + 1];
      return {
        id: "sivil", tur: "sivil", ad: "Sivil ekip", ilce: "", enlem: e, boylam: b, dk: t + rota.sureler[i], parca: i,
        bilinen: false, durdur: false, islendi: false,
      };
    }
    t += rota.sureler[i];
  }
  return null;
}

/** Durdurma kurası: araba boş mu, çevirmenin türü, onur ve günlük sınır. kalan: bugün daha kaç kere
 *  durdurulabilir. */
export function kuraCek(gs: Gecis[], yolcu: boolean, onur: number, kalan: number, ayar: Ayarlar,
  r: () => number = Math.random): Gecis[] {
  const a = ayar.cevirme;
  let hak = kalan;
  return gs.map((g) => {
    if (hak <= 0) return g;
    const p = (yolcu ? a.durdurma.yolcu : a.durdurma.bos) * (a.tur_carpani[g.tur] ?? 1) * polisCarpani(onur, ayar);
    if (r() < p) {
      hak--;
      return { ...g, durdur: true };
    }
    return g;
  });
}

/** Geçişlerde araba yavaşlar (durdurulan boş arabada polis bekletir): süreler eklenir, geçiş anları kayar. */
export function yavaslat(rota: Rota, gs: Gecis[], ayar: Ayarlar, yolcu: boolean): { rota: Rota; gecisler: Gecis[] } {
  if (!gs.length) return { rota, gecisler: gs };
  const sureler = [...rota.sureler];
  const ekler = new Map<number, number>();
  for (const g of gs) {
    const ek = ayar.cevirme.yavaslama_dk + (!yolcu && g.durdur ? ayar.cevirme.bekletme_dk : 0);
    ekler.set(g.parca, (ekler.get(g.parca) ?? 0) + ek);
  }
  for (const [i, ek] of ekler) sureler[i] = (sureler[i] ?? 0) + ek;
  const birikim: number[] = [0];
  for (let i = 0; i < sureler.length; i++) birikim.push(birikim[i] + sureler[i]);
  const yeni = gs.map((g) => {
    // Araba noktaya, yavaşladığı parçanın ortasında varır.
    const dk = birikim[g.parca] + sureler[g.parca] / 2;
    return { ...g, dk };
  });
  return { rota: { ...rota, sureler, sure_dk: birikim[birikim.length - 1] }, gecisler: yeni };
}

/**
 * Polis bekletti: arabanın durduğu noktaya (parçanın ortası) duran bir parça eklenir.
 * Araba noktada bekler, sonra kaldığı yerden devam eder; sonraki geçişler o kadar kayar.
 */
export function bekletmeEkle(rota: Rota, gs: Gecis[], g: Gecis, dk: number): { rota: Rota; gecisler: Gecis[] } {
  const i = g.parca;
  if (i < 0 || i >= rota.sureler.length || i + 1 >= rota.noktalar.length) return { rota, gecisler: gs };
  const [a, b] = [rota.noktalar[i], rota.noktalar[i + 1]];
  const orta: [number, number] = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  const yarim = rota.sureler[i] / 2;
  const oran = rota.oranlar?.[i] ?? 1;
  const noktalar = [...rota.noktalar.slice(0, i + 1), orta, orta, ...rota.noktalar.slice(i + 1)];
  const sureler = [...rota.sureler.slice(0, i), yarim, dk, yarim, ...rota.sureler.slice(i + 1)];
  const oranlar = rota.oranlar ? [...rota.oranlar.slice(0, i), oran, 0, oran, ...rota.oranlar.slice(i + 1)] : rota.oranlar;
  const gecisler = gs.map((x) => x === g ? x : x.dk > g.dk ? { ...x, dk: x.dk + dk, parca: x.parca + 2 } : x);
  return { rota: { ...rota, noktalar, sureler, oranlar, sure_dk: rota.sure_dk + dk }, gecisler };
}

// MARK: Durdurulunca

export const sansEtiketi = (p: number, ayar: Ayarlar) =>
  p >= ayar.cevirme.sans.yuksek ? "Yüksek" : p >= ayar.cevirme.sans.orta ? "Orta" : "Düşük";

export interface CezaDurumu {
  ehliyet_yok: boolean;
  arac_bedeli_kurus: number; // rent a car'ın 60 günlük kirası (kiralık arabada)
}

/** Yakalanınca kesilecekler: kalem kalem (tutar) ve ehliyete el koyma günü. */
export function cezaKalemleri(secim: string, c: CezaDurumu, ayar: Ayarlar) {
  const k = ayar.cevirme.ceza;
  const kalemler: { ad: string; kurus: number }[] = [{ ad: "Korsan taşımacılık cezası", kurus: k.korsan_kurus }];
  if (secim === "kac") kalemler.push({ ad: "Polisten kaçma cezası", kurus: k.kacma_kurus });
  if (secim === "rusvet") kalemler.push({ ad: "Rüşvet teklifi cezası", kurus: ayar.cevirme.rusvet.ret_ek_ceza_kurus });
  if (c.ehliyet_yok) kalemler.push({ ad: "Ehliyetsiz araç kullanma", kurus: k.ehliyetsiz_kurus });
  if (c.arac_bedeli_kurus > 0) {
    kalemler.push({ ad: `Rent a car · ${k.rentacar_gun} günlük kira`, kurus: c.arac_bedeli_kurus });
  }
  return { kalemler, ehliyet_gun: secim === "kac" ? k.kacma_ehliyet_gun : k.ehliyet_gun };
}

/** "Durduruldun" kartı: dört seçenek, şansları ve yakalanınca olacaklar. Doğru cevaplar telefona gitmez. */
export function durdurmaOzeti(d: Durdurma, c: CezaDurumu, para: number, ayar: Ayarlar) {
  const a = ayar.cevirme, o = ayar.onur.degisim;
  const toplam = (secim: string) => {
    const x = cezaKalemleri(secim, c, ayar);
    return { kurus: x.kalemler.reduce((t, k) => t + k.kurus, 0), ehliyet_gun: x.ehliyet_gun };
  };
  const akrabaSans = (1 - a.sorgu_ihtimali) + a.sorgu_ihtimali * a.yolcu_tutar;
  const rusvetler = [
    ...(d.polis_istedi ? [{ kurus: d.polis_istedi, sans: 1, istedi: true }] : []),
    ...a.rusvet.teklifler.filter(([kurus]) => kurus !== d.polis_istedi)
      .map(([kurus, sans]) => ({ kurus, sans, istedi: false })),
  ].map((x) => ({ ...x, sans_etiketi: sansEtiketi(x.sans, ayar), yetiyor: para >= x.kurus }));
  return {
    tur: d.tur,
    ad: d.ad,
    enlem: d.enlem,
    boylam: d.boylam,
    an: d.an,
    polis_istedi: d.polis_istedi,
    sorgu: d.sorgu ? { sorular: d.sorgu.sorular.map(({ soru, secenekler }) => ({ soru, secenekler })) } : null,
    secenekler: [
      { id: "akraba", ad: "Akrabam de", sans: akrabaSans, sans_etiketi: sansEtiketi(akrabaSans, ayar),
        onur: o.yalan, yakalanirsa: toplam("akraba") },
      { id: "rusvet", ad: "Rüşvet teklif et", sans: null, sans_etiketi: null, onur: o.rusvet,
        yakalanirsa: toplam("rusvet"), tutarlar: rusvetler },
      { id: "kac", ad: "Kaç", sans: a.kac.basari, sans_etiketi: sansEtiketi(a.kac.basari, ayar), onur: o.kac,
        yakalanirsa: toplam("kac") },
      { id: "dogru", ad: "Doğruyu söyle", sans: 0, sans_etiketi: null, onur: o.dogru, yakalanirsa: toplam("dogru") },
    ],
  };
}

/** Çapraz sorgu: "Yolcunun adı ne?" ve "Nereye gidiyorsunuz?", üçer seçenek (biri doğru). */
export function sorguUret(yolcuAdi: string, varisAdi: string, yerAdlari: string[], ayar: Ayarlar,
  r: () => number = Math.random) {
  const karistirListe = (dogru: string, yanlislar: string[]) => {
    const liste = [dogru, ...yanlislar.slice(0, 2)];
    for (let i = liste.length - 1; i > 0; i--) {
      const j = Math.floor(r() * (i + 1));
      [liste[i], liste[j]] = [liste[j], liste[i]];
    }
    return { secenekler: liste, dogru: liste.indexOf(dogru) };
  };
  const [ad, soyad] = [yolcuAdi.split(" ")[0], yolcuAdi.split(" ").slice(1).join(" ")];
  const sahte = new Set<string>();
  while (sahte.size < 2) {
    // Benzer isimler: ya ad ya soyad aynı kalır, ezber gerçekten gereksin.
    const yeniAd = r() < 0.5 ? ad : ayar.teklif.adlar[Math.floor(r() * ayar.teklif.adlar.length)];
    const yeniSoyad = yeniAd === ad ? ayar.teklif.soyadlar[Math.floor(r() * ayar.teklif.soyadlar.length)] : soyad;
    const s = `${yeniAd} ${yeniSoyad}`;
    if (s !== yolcuAdi) sahte.add(s);
  }
  const yerler = [...new Set(yerAdlari.filter((x) => x !== varisAdi))];
  return {
    sorular: [
      { soru: "Yolcunun adı ne?", ...karistirListe(yolcuAdi, [...sahte]) },
      { soru: "Nereye gidiyorsunuz?", ...karistirListe(varisAdi, yerler) },
    ],
  };
}

/** Telefona giden yolculuk çevirme bilgisi: sadece bilinen geçişler, dolaşma süresi, durdurulduysa kart. */
export function telefonaCevirme(k: CevirmeKaydi | null, durdurma: ReturnType<typeof durdurmaOzeti> | null) {
  if (!k) return null;
  const bilinen = (gs: Gecis[] | undefined, asama: string) =>
    (gs ?? []).filter((g) => g.bilinen).map((g) => ({ id: g.id, ad: g.ad, enlem: g.enlem, boylam: g.boylam, dk: g.dk, asama }));
  return {
    uyari: k.uyari ?? [],
    dolas_ek_dk: k.dolas && !k.dolasildi ? k.dolas.ek_dk : null,
    dolasildi: !!k.dolasildi,
    gecisler: [...bilinen(k.alisa, "alisa"), ...bilinen(k.yolculuk, "yolculuk")],
    durdurma,
  };
}
