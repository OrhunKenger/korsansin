// Yolculuk döngüsü: durumlar ve aralarındaki geçişler (Backend/yolculuk.py'nin aynısı).
//   teklif --Kabul Et--> yolcuya_gidiliyor --Yolcuyu Al--> yolcu_arabada -> goturuluyor
//   --(varış)--> varildi --Parayı Al--> odendi
// Yan yollar: teklif -> reddedildi | sure_doldu; yolcuya_gidiliyor -> iptal; varildi -> kacti

export const GECISLER: Record<string, string[]> = {
  teklif: ["yolcuya_gidiliyor", "reddedildi", "sure_doldu"],
  yolcuya_gidiliyor: ["yolcu_arabada", "iptal"],
  yolcu_arabada: ["goturuluyor"],
  goturuluyor: ["varildi"],
  varildi: ["odendi", "kacti"],
  odendi: [],
  reddedildi: [],
  sure_doldu: [],
  iptal: [],
  kacti: [],
};

export const AKTIF = ["teklif", "yolcuya_gidiliyor", "yolcu_arabada", "goturuluyor", "varildi"];

export class GecersizGecis extends Error {}

export interface Kayit {
  durum: string;
  an: string; // ISO
}

/** Sırayla geçişleri uygular; izin yoksa hata verir. Yeni durum ve geçmişi döner. */
export function gecis(durum: string, gecmis: Kayit[], yeniler: string[], an: Date) {
  let d = durum;
  const g = [...gecmis];
  for (const y of yeniler) {
    if (!GECISLER[d]?.includes(y)) throw new GecersizGecis(`${d} -> ${y} geçişine izin yok.`);
    d = y;
    g.push({ durum: y, an: an.toISOString() });
  }
  return { durum: d, gecmis: g };
}
