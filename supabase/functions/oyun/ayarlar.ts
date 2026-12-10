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
  // Tüketim hıza göre: [km/s, litre/100 km]; arası doğrusal. Bu eğri Egeo 1.3 Multijet'in
  // (karma 4,4 L): fabrika verisi şehir içi 5,2 / şehir dışı 3,5 L; İstanbul trafiğinde gerçekçi
  // olsun diye sıkışıkta ~9, şehir içinde ~5,5, otoyolda ~4,3 L. Diğer arabalar kendi karma
  // tüketimlerine oranla aynı eğriyi kullanır (elektrikte kWh).
  tuketim: {
    taban_karma: 4.4,
    egri: [[5, 11], [10, 9], [20, 7.2], [35, 5.8], [50, 5.2], [70, 4.5], [90, 4.3], [110, 4.9], [130, 5.8]] as
      [number, number][],
  },
  // Yakıt fiyatları (kuruş/litre; elektrik kuruş/kWh). İstanbul, 8 Aralık 2026 (motorin, benzin);
  // LPG Avrupa yakası 5 Aralık 2026 (Petrol Ofisi); elektrik DC hızlı şarj ~13 TL/kWh (Ekim 2026).
  yakit: {
    fiyat_kurus: { motorin: 85_80, benzin: 72_65, lpg: 46_50, elektrik: 13_00 } as Record<string, number>,
  },
  oyuncu: {
    baslangic_parasi_kurus: 10_000_00,
    // Yeni oyuncu arabasız, buraya en yakın rent a car şubesinin önünde başlar (Kadıköy).
    baslangic_konum: { enlem: 40.9903, boylam: 29.0290 },
  },
  // Rent a car (10.12 kararları).
  kiralama: {
    veri_yili: 2026, // katalogdaki piyasa fiyatlarının yılı
    kira_orani: 0.0016, // günlük kira = değer × bu oran × firma çarpanı (Egeo ≈ 1.500 TL tutsun diye)
    // [en az gün, indirim]: 1-2 gün yok, 3-6 %5, 7-29 %10, 30+ %25
    indirimler: [[1, 0], [3, 0.05], [7, 0.10], [30, 0.25]] as [number, number][],
    // Şubede fiyat = uygulama fiyatı × (1 − fark). Fark ilan başına bu aralıkta:
    // şubede %15'e kadar ucuz, uygulamada %5'e kadar ucuz olabilir.
    yerinde_fark: { en_az: -0.05, en_cok: 0.15 },
    // Kendi fiyat verisi olmayan modellerde yıllık değer kaybı (sınıfa göre).
    // (Verisi olan modellerin ortalaması: Egea 0,973, Clio 0,952, Golf 0,963, BMW 3 0,917.)
    yillik_dusus: { ekonomi: 0.955, orta: 0.95, luks: 0.91 } as Record<string, number>,
    yillik_km: 20_000,
    // Filoda hangi sınıftan ne sıklıkta araba çıkar.
    sinif_agirligi: {
      buyuk: { ekonomi: 3, orta: 3, luks: 1 } as Record<string, number>,
      kucuk: { ekonomi: 4, orta: 2, luks: 0.15 } as Record<string, number>,
    },
    varis_toleransi_m: 80, // şubede sayılmak için en fazla bu kadar uzakta
    yakin_sube_sayisi: 15, // uygulamada listelenen şube sayısı
    en_cok_gun: 60,
    // Kiralık arabaların boya rengi ve sıklığı (Türkiye'de beyaz ve gri en yaygın).
    renkler: [["beyaz", 0.34], ["gri", 0.2], ["siyah", 0.16], ["gumus", 0.13], ["lacivert", 0.1], ["kirmizi", 0.07]] as [
      string,
      number,
    ][],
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
