// Bütün ayarlanabilir değerler. Koddakiler sadece varsayılan:
// public.ayarlar tablosundaki (jsonb) değerler bunların üstüne yazılır; ileride panelden değişir.

export const VARSAYILAN = {
  zaman: {
    hiz: 60, // gerçek 1 saniye = oyunda kaç saniye
    baslangic_saati: 9, // ilk gün kaçta başlar
    utc_farki_saat: 3, // Türkiye: UTC+3
  },
  rota: {
    osrm_adres: "https://router.project-osrm.org", // geliştirmede deneme sunucusu; yayında kendi sunucumuz
    kis_aylari: [11, 12, 1, 2, 3, 4],
    en_dusuk_hiz: 15, // km/s; trafik verisi olmayan karede OSRM hızı bu aralıkta tutulur
    en_yuksek_hiz: 110,
    zaman_asimi_ms: 15000,
  },
  ucret: {
    en_az_kurus: 400_00,
    // [bu km'ye kadar, km başına kuruş]; son kademe sınırsız (null).
    kademeler: [[10, 30_00], [30, 26_00], [null, 23_00]] as [number | null, number][],
  },
  // Oyuncunun arabası (ilk sürümde tek araba). Tüketim hıza göre: [km/s, litre/100 km];
  // arası doğrusal. Fabrika verisi şehir içi 5,2 / şehir dışı 3,5 L; İstanbul trafiğinde gerçekçi
  // olsun diye sıkışıkta ~9, şehir içinde ~5,5, otoyolda ~4,3 L.
  arac: {
    model: "Fiyat Egeo 1.3 Multijet",
    yakit_turu: "motorin",
    depo_l: 45,
    tuketim: [[5, 11], [10, 9], [20, 7.2], [35, 5.8], [50, 5.2], [70, 4.5], [90, 4.3], [110, 4.9], [130, 5.8]] as
      [number, number][],
  },
  // Yakıt fiyatları (kuruş/litre; elektrik kuruş/kWh). İstanbul, 8 Aralık 2026.
  yakit: {
    fiyat_kurus: { motorin: 85_80, benzin: 72_65, lpg: 0, elektrik: 0 } as Record<string, number>,
  },
  oyuncu: {
    baslangic_parasi_kurus: 10_000_00,
    arac_baslangic: { enlem: 40.9903, boylam: 29.0290 }, // ilk sürümde geçici: Kadıköy
  },
  teklif: {
    yolculuk_turleri: ["avm", "hastane", "stadyum", "havalimani", "meydan"],
    yakin_yer_sayisi: 8, // yolcu arabaya en yakın bu kadar yerin birinden çıkar
    en_az_km: 2, // varış, alış yerinden kuş uçuşu bu aralıkta
    en_fazla_km: 25,
    cevap_suresi_sn: 30, // teklif bu kadar gerçek saniyede cevaplanmazsa düşer
    en_az_bekleme_dk: 0, // sonraki yolcu için bekleme (oyun dakikası)
    en_fazla_bekleme_dk: 90,
    adlar: [
      "Ahmet", "Mehmet", "Mustafa", "Ali", "Hüseyin", "Hasan", "İbrahim", "Murat", "Emre", "Burak",
      "Can", "Kerem", "Oğuz", "Serkan", "Volkan", "Yusuf", "Ömer", "Eren", "Barış", "Tolga",
      "Ayşe", "Fatma", "Emine", "Zeynep", "Elif", "Merve", "Büşra", "Esra", "Selin", "Derya",
      "Gamze", "Ceren", "Ebru", "Hülya", "Sevgi", "Nur", "İrem", "Damla", "Ece", "Pınar",
    ],
    soyadlar: [
      "Yılmaz", "Kaya", "Demir", "Şahin", "Çelik", "Yıldız", "Yıldırım", "Öztürk", "Aydın", "Özdemir",
      "Arslan", "Doğan", "Kılıç", "Aslan", "Çetin", "Kara", "Koç", "Kurt", "Özkan", "Şimşek",
      "Polat", "Korkmaz", "Erdem", "Güneş", "Aksoy", "Tekin", "Bulut", "Avcı", "Uçar", "Tunç",
    ],
  },
};

export type Ayarlar = typeof VARSAYILAN;

// deno-lint-ignore no-explicit-any
function birlestir(taban: any, ust: any): any {
  if (ust === undefined || ust === null) return taban;
  if (typeof taban !== "object" || Array.isArray(taban)) return ust;
  const sonuc = { ...taban };
  for (const k of Object.keys(ust)) sonuc[k] = birlestir(taban[k], ust[k]);
  return sonuc;
}

export function ayarlariKur(tablodan: unknown): Ayarlar {
  return birlestir(VARSAYILAN, tablodan) as Ayarlar;
}
