// Rota: arabanın gideceği yol, süresi ve korsan ücreti (Backend/rota.py'nin aynısı).
// - Yolun çizgisini OSRM verir.
// - Süre İBB trafik tablosundaki gerçek ölçülmüş hızla, oyun saatine göre parça parça hesaplanır.
// - Ücret korsan kademesiyle (kuruş).

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Ayarlar } from "./ayarlar.ts";
import { ileri, type OyunZamani } from "./zaman.ts";

export type Nokta = [number, number]; // [enlem, boylam]

export interface Rota {
  noktalar: Nokta[];
  sureler: number[]; // her nokta arası, oyun dakikası
  oranlar: number[]; // her nokta arası trafik: hız / boş yol hızı (1 = akıcı); verisi yoksa 1
  yakit_l: number; // bu yolda yakılacak yakıt (arabanın hıza göre tüketiminden)
  mesafe_m: number;
  sure_dk: number;
}

const BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz";

export function geohash(enlem: number, boylam: number, hassasiyet = 6): string {
  const enl = [-90, 90], boy = [-180, 180];
  let sonuc = "", bit = 0, deger = 0, boylamSirasi = true;
  while (sonuc.length < hassasiyet) {
    const [aralik, x] = boylamSirasi ? [boy, boylam] : [enl, enlem];
    const orta = (aralik[0] + aralik[1]) / 2;
    if (x >= orta) {
      deger = (deger << 1) | 1;
      aralik[0] = orta;
    } else {
      deger <<= 1;
      aralik[1] = orta;
    }
    boylamSirasi = !boylamSirasi;
    if (++bit === 5) {
      sonuc += BASE32[deger];
      bit = 0;
      deger = 0;
    }
  }
  return sonuc;
}

export function korsanUcreti(mesafeM: number, a: Ayarlar["ucret"]): number {
  const km = mesafeM / 1000;
  let toplam = 0, alt = 0;
  for (const [ust, kmBasi] of a.kademeler) {
    if (km <= alt) break;
    const sinir = ust ?? Infinity;
    toplam += (Math.min(km, sinir) - alt) * kmBasi;
    alt = sinir;
  }
  return Math.max(a.en_az_kurus, Math.round(toplam));
}

export class RotaBulunamadi extends Error {}

/** Hıza göre 100 km'de litre (ayardaki eğriden doğrusal ara değer). */
export function yuzKmTuketim(hiz: number, egri: [number, number][]): number {
  if (hiz <= egri[0][0]) return egri[0][1];
  for (let i = 1; i < egri.length; i++) {
    const [h1, l1] = egri[i - 1], [h2, l2] = egri[i];
    if (hiz <= h2) return l1 + (l2 - l1) * (hiz - h1) / (h2 - h1);
  }
  return egri[egri.length - 1][1];
}

async function osrm(baslangic: Nokta, varis: Nokta, a: Ayarlar["rota"]) {
  const [e1, b1] = baslangic, [e2, b2] = varis;
  const adres = `${a.osrm_adres}/route/v1/driving/${b1},${e1};${b2},${e2}` +
    "?overview=full&geometries=geojson&annotations=distance,duration";
  const yanit = await fetch(adres, {
    headers: { "User-Agent": "routing-dev-client" },
    signal: AbortSignal.timeout(a.zaman_asimi_ms),
  });
  const veri = await yanit.json();
  if (veri.code !== "Ok" || !veri.routes?.length) throw new RotaBulunamadi(veri.code ?? "bilinmiyor");
  return veri.routes[0];
}

/** Rotadaki karelerin trafik hızları: "geohash|gün|saat" -> [hız, boş yol hızı] (tek SQL çağrısı). */
async function trafikHizlari(
  db: SupabaseClient, kareler: string[], mevsim: string, gunler: number[],
): Promise<Map<string, [number, number]>> {
  const { data, error } = await db.rpc("trafik_hizlari", { kareler, mevsim_: mevsim, gunler });
  if (error) throw error;
  return new Map(Object.entries((data ?? {}) as Record<string, [number, number]>));
}

/** baslangic/varis: [enlem, boylam]. simdi: yolculuğun başladığı oyun anı.
 *  egri: arabanın hıza göre tüketimi (kiralama.ts → tuketimEgrisi). */
export async function rotaBul(
  db: SupabaseClient, baslangic: Nokta, varis: Nokta, simdi: OyunZamani, ayar: Ayarlar,
  egri: [number, number][],
): Promise<Rota> {
  const r = await osrm(baslangic, varis, ayar.rota);
  const noktalar: Nokta[] = r.geometry.coordinates.map(([b, e]: number[]) => [e, b]);
  const mesafeler: number[] = r.legs[0].annotation.distance;
  const osrmSureleri: number[] = r.legs[0].annotation.duration;
  const z = await zamanla(db, noktalar, mesafeler, (i) => {
    const os = osrmSureleri[i];
    return os > 0 ? (mesafeler[i] / 1000) / (os / 3600) : undefined;
  }, simdi, ayar, egri);
  return { noktalar, ...z, mesafe_m: Number(r.distance) };
}

/** İki nokta arası metre (kuş uçuşu; rota parçaları kısa olduğu için yeterli). */
export function metre(a: Nokta, b: Nokta): number {
  const R = 6_371_000, r = Math.PI / 180;
  const de = (b[0] - a[0]) * r, db = (b[1] - a[1]) * r;
  const h = Math.sin(de / 2) ** 2 + Math.cos(a[0] * r) * Math.cos(b[0] * r) * Math.sin(db / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

/** Aynı yolu verilen oyun anına göre yeniden zamanlar: süre, trafik ve yakıt o saatin trafiğiyle.
 *  Teklif ile yolculuğun başlaması arasında saatler geçebilir (gece 3'te akşam trafiği hatası, 10.12). */
export async function yenidenZamanla(
  db: SupabaseClient, rota: Rota, simdi: OyunZamani, ayar: Ayarlar, egri: [number, number][],
): Promise<Rota> {
  const n = rota.noktalar;
  if (n.length < 2) return rota;
  const mesafeler = n.slice(1).map((p, i) => metre(n[i], p));
  // Trafik verisi olmayan parçada eski hız (OSRM'den gelmişti) korunur.
  const z = await zamanla(db, n, mesafeler, (i) => {
    const dk = rota.sureler?.[i] ?? 0;
    return dk > 0 ? (mesafeler[i] / 1000) / (dk / 60) : undefined;
  }, simdi, ayar, egri);
  return { ...rota, ...z };
}

/** Noktanın bir doğru parçasına en yakın uzaklığı (metre) ve parçadaki yeri (0-1). Kısa mesafede düzlem yeterli. */
export function parcayaUzaklik(p: Nokta, a: Nokta, b: Nokta): { m: number; oran: number } {
  const r = Math.PI / 180, k = Math.cos(p[0] * r) * 6_371_000 * r, e = 6_371_000 * r;
  const ax = (a[1] - p[1]) * k, ay = (a[0] - p[0]) * e, bx = (b[1] - p[1]) * k, by = (b[0] - p[0]) * e;
  const dx = bx - ax, dy = by - ay, uz = dx * dx + dy * dy;
  const t = uz > 0 ? Math.max(0, Math.min(1, -(ax * dx + ay * dy) / uz)) : 0;
  return { m: Math.hypot(ax + t * dx, ay + t * dy), oran: t };
}

/** Rota çizgisinin noktaya en yakın uzaklığı (metre). */
export function rotayaUzaklik(n: Nokta[], p: Nokta): number {
  let en = Infinity;
  for (let i = 0; i + 1 < n.length; i++) en = Math.min(en, parcayaUzaklik(p, n[i], n[i + 1]).m);
  return en;
}

/** Çevirmeden kaçınan başka yol (durak haber verince "Dolaş"). Önce OSRM'nin alternatif yolları, olmazsa
 *  kaçınılacak noktanın iki yanından geçen yollar denenir. Hiçbiri kaçınamazsa null. */
export async function alternatifRota(
  db: SupabaseClient, baslangic: Nokta, varis: Nokta, kacin: Nokta[], yaricapM: number, simdi: OyunZamani,
  ayar: Ayarlar, egri: [number, number][],
): Promise<Rota | null> {
  const temiz = (n: Nokta[]) => kacin.every((p) => rotayaUzaklik(n, p) > yaricapM * 1.5);
  const kur = async (r: { geometry: { coordinates: number[][] }; distance: number; duration: number }) => {
    const noktalar: Nokta[] = r.geometry.coordinates.map(([b, e]) => [e, b]);
    if (noktalar.length < 2 || !temiz(noktalar)) return null;
    const mesafeler = noktalar.slice(1).map((p, i) => metre(noktalar[i], p));
    const ortHiz = r.duration > 0 ? (r.distance / 1000) / (r.duration / 3600) : undefined;
    const z = await zamanla(db, noktalar, mesafeler, () => ortHiz, simdi, ayar, egri);
    return { noktalar, ...z, mesafe_m: Number(r.distance) } as Rota;
  };
  try {
    for (const r of await osrmYollar([baslangic, varis], ayar.rota, true)) {
      const rota = await kur(r);
      if (rota) return rota;
    }
    // Yan noktadan dolaş: ilk çevirmenin, yolun gidiş yönüne dik iki yanı (yakından uzağa).
    const p = kacin[0];
    const r = Math.PI / 180;
    const dx = (varis[1] - baslangic[1]) * Math.cos(p[0] * r), dy = varis[0] - baslangic[0];
    const uz = Math.hypot(dx, dy) || 1;
    for (const m of [700, 1400]) {
      for (const yon of [1, -1]) {
        const derece = m / 111_000;
        const yan: Nokta = [p[0] + yon * (dx / uz) * derece, p[1] - yon * (dy / uz) * derece / Math.cos(p[0] * r)];
        const [ilk] = await osrmYollar([baslangic, yan, varis], ayar.rota, false).catch(() => []);
        if (!ilk) continue;
        const rota = await kur(ilk);
        if (rota) return rota;
      }
    }
  } catch (e) {
    console.error("alternatif rota bulunamadı", e);
  }
  return null;
}

async function osrmYollar(noktalar: Nokta[], a: Ayarlar["rota"], alternatifler: boolean) {
  const koordinat = noktalar.map(([e, b]) => `${b},${e}`).join(";");
  const adres = `${a.osrm_adres}/route/v1/driving/${koordinat}?overview=full&geometries=geojson` +
    (alternatifler ? "&alternatives=3" : "");
  const yanit = await fetch(adres, {
    headers: { "User-Agent": "routing-dev-client" },
    signal: AbortSignal.timeout(a.zaman_asimi_ms),
  });
  const veri = await yanit.json();
  if (veri.code !== "Ok" || !veri.routes?.length) return [];
  return veri.routes as { geometry: { coordinates: number[][] }; distance: number; duration: number }[];
}

/** Parça parça süre/trafik/yakıt: oyun saatine göre İBB trafik hızı, yoksa yedek hız. */
async function zamanla(
  db: SupabaseClient, noktalar: Nokta[], mesafeler: number[], yedekHiz: (i: number) => number | undefined,
  simdi: OyunZamani, ayar: Ayarlar, egri: [number, number][],
): Promise<Pick<Rota, "sureler" | "oranlar" | "sure_dk" | "yakit_l">> {
  const a = ayar.rota;
  const kareler = mesafeler.map((_, i) =>
    geohash((noktalar[i][0] + noktalar[i + 1][0]) / 2, (noktalar[i][1] + noktalar[i + 1][1]) / 2)
  );
  const mevsimi = (ay: number) => (a.kis_aylari.includes(ay) ? "kis" : "yaz");
  const ilkMevsim = mevsimi(simdi.ay);
  // Uzun yolculuk gece yarısını geçebilir: o gün ve ertesi gün.
  const gunler = [simdi.haftaninGunu, (simdi.haftaninGunu + 1) % 7];
  const hizlar = await trafikHizlari(db, [...new Set(kareler)], ilkMevsim, gunler);

  let an = simdi, kalanDk = 0, yakit = 0;
  const sureler: number[] = [];
  const oranlar: number[] = [];
  mesafeler.forEach((mesafe, i) => {
    if (mesafe <= 0) {
      sureler.push(0);
      oranlar.push(oranlar.at(-1) ?? 1);
      return;
    }
    const kayit = hizlar.get(`${kareler[i]}|${an.haftaninGunu}|${an.saat}`);
    let hiz = kayit?.[0];
    oranlar.push(kayit && kayit[1] > 0 ? Math.round(Math.min(1, kayit[0] / kayit[1]) * 100) / 100 : 1);
    if (hiz === undefined) hiz = yedekHiz(i) ?? a.en_dusuk_hiz;
    hiz = Math.min(a.en_yuksek_hiz, Math.max(a.en_dusuk_hiz, hiz));
    const dk = (mesafe / 1000) / hiz * 60;
    sureler.push(dk);
    yakit += (mesafe / 1000) * yuzKmTuketim(hiz, egri) / 100;
    // Oyun saatini dakika dakika ilerlet (küsurat birikir).
    kalanDk += dk;
    if (kalanDk >= 1) {
      an = ileri(an, Math.floor(kalanDk));
      kalanDk -= Math.floor(kalanDk);
    }
  });

  return {
    sureler,
    oranlar,
    sure_dk: sureler.reduce((x, y) => x + y, 0),
    yakit_l: Math.round(yakit * 1000) / 1000,
  };
}
