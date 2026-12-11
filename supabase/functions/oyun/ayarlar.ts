// Bütün ayarlanabilir değerler. Koddakiler sadece varsayılan:
// public.ayarlar tablosundaki (jsonb) değerler bunların üstüne yazılır; ileride panelden değişir.

export const VARSAYILAN = {
  // Onur (13.12): -100..100, 0'dan başlar. Bölgeler alt sınırlarıyla (Orhun'un adları).
  onur: {
    bolgeler: [
      { ad: "Belalı", alt: -100 },
      { ad: "Yamuk", alt: -60 },
      { ad: "Sıradan", alt: -20 },
      { ad: "Sözü Geçer", alt: 21 },
      { ad: "Mert", alt: 61 },
    ],
    degisim: { acil: 5, dogru: 3, yalan: -2, rusvet: -8, kac: -10 } as Record<string, number>,
    polis_etkisi: 0.3, // onur +100'de polis %30 daha az durdurur, -100'de %30 daha çok
    sag_etkisi: 10, // onur ±100'de ŞAG'da 5 yıldızın ağırlığına eklenen/çıkan puan (ağırlıklar toplamı 100)
  },
  // Korsan durakları (13.12): haritada yok, İnternet'ten bulunur; üyeyken korsan yolcu yönlendirir.
  durak: {
    periyotlar: {
      gunluk: { ad: "Günlük", gun: 1, carpan: 1 },
      haftalik: { ad: "Haftalık", gun: 7, carpan: 6 },
      aylik: { ad: "Aylık", gun: 30, carpan: 24 },
    } as Record<string, { ad: string; gun: number; carpan: number }>,
    yogunluk_carpani: [1.4, 1.2, 1, 0.85, 0.7], // yolcu bekleme süresi çarpanı, yoğunluk 1..5
    uyari_dk: 120, // kiranın bitmesine bu kadar oyun dakikası kala sahip haber verir
    // Durağın bir çevirmeyi bilme ihtimali: büyüklüğe göre × (başka ilçedeyse) × güvenilirliğe göre
    bilgi: { buyukluk: [0.35, 0.55, 0.75], baska_ilce: 0.5, guvenilirlik: [0.6, 0.7, 0.8, 0.9, 1] },
    arama_sonuc: 15,
  },
  // Çevirme (13.12). Saatler oyun saati; 24'ü geçen değer ertesi gün demek.
  cevirme: {
    yaricap_m: 120, // rota noktaya bu kadar yakından geçerse çevirmeden geçmiş sayılır
    yavaslama_dk: 1.5, // çevirme noktasında araba yavaşlar
    gunluk_en_cok: 2, // bir oyun gününde en fazla durdurulma
    durdurma: { bos: 0.10, yolcu: 0.30 },
    tur_carpani: {
      kopru: 1, gise: 1, anayol: 0.9, havalimani: 1.4, sokak: 1, alkol: 0.7, huzur: 1.1, sivil: 1,
    } as Record<string, number>,
    sivil_ihtimal: 0.04, // yolcuyla her yolculukta gezici sivil ekibe denk gelme
    trafik_pencereleri: [[7, 10], [15, 19]] as [number, number][], // köprü, gişe, ana yol
    trafik_nokta: [1, 3] as [number, number],
    trafik_sure_saat: [1.5, 3] as [number, number],
    havalimani_ihtimal: 0.5,
    havalimani_sure_saat: [2, 4] as [number, number],
    sokak_nokta: [2, 5] as [number, number],
    sokak_saatler: [8, 26] as [number, number], // sokak çevirmeleri bu aralıkta başlar
    sokak_sure_saat: [1.5, 3] as [number, number],
    alkol: { gunler: [4, 5], bas: 22, bit: 27, nokta: [2, 3] as [number, number], ilceler: ["Kadıköy", "Beşiktaş", "Beyoğlu"] },
    huzur: { ihtimal: 0.1, bas: 20.5, bit: 24.5, nokta: [8, 12] as [number, number] },
    // İlçe çevirme puanı (1-5, Backend/veri/ilceler/ilce_profili.csv): sokak çevirmesi ağırlığı puan².
    ilce_puani: {
      "Beyoğlu": 5, "Beşiktaş": 5, "Fatih": 4, "Kadıköy": 5, "Kartal": 2, "Küçükçekmece": 3, "Pendik": 3,
      "Ümraniye": 4, "Üsküdar": 3, "Ataşehir": 5, "Bahçelievler": 4, "Bağcılar": 5, "Başakşehir": 2, "Esenyurt": 4,
      "Eyüpsultan": 2, "Maltepe": 3, "Sarıyer": 2, "Şişli": 5, "Avcılar": 5, "Bakırköy": 3, "Esenler": 2,
      "Gaziosmanpaşa": 3, "Kâğıthane": 4, "Sultangazi": 2, "Zeytinburnu": 3, "Arnavutköy": 1, "Bayrampaşa": 4,
      "Beylikdüzü": 3, "Büyükçekmece": 1, "Güngören": 4, "Sancaktepe": 2, "Tuzla": 2, "Adalar": 1, "Beykoz": 1,
      "Silivri": 1, "Sultanbeyli": 4, "Çatalca": 1, "Çekmeköy": 1, "Şile": 1,
    } as Record<string, number>,
    haber_onceden_dk: 30, // bilinen çevirme açılmadan bu kadar önce haritada görünür
    // Durdurulunca
    sorgu_ihtimali: 0.6, // "Akrabam" deyince polisin çapraz sorguya geçmesi
    yolcu_tutar: 0.85, // sorguda yolcunun sözünü tutması
    rusvet: {
      polis_ister: 0.2,
      polis_tutari_kurus: [3_000_00, 8_000_00] as [number, number],
      teklifler: [[2_000_00, 0.3], [5_000_00, 0.5], [10_000_00, 0.7]] as [number, number][],
      ret_ek_ceza_kurus: 50_000_00,
    },
    kac: {
      basari: 0.5,
      plaka_ihtimal: 0.4, // kurtulunca plakanın not alınmış olması
      plaka_cezasi_kurus: 100_000_00,
      plaka_gecikme_saat: [2, 8] as [number, number],
    },
    bekletme_dk: 4, // kurtulsan da polis bu kadar bekletir
    // Gerçek cezalar (KARARLAR → Polis). Rent a car bağlanan araç için 60 günlük kira ister (Orhun, 13.12).
    ceza: {
      korsan_kurus: 100_000_00,
      kacma_kurus: 200_000_00,
      ehliyetsiz_kurus: 40_000_00,
      ehliyet_gun: 30,
      kacma_ehliyet_gun: 60,
      arac_gun: 60,
      rentacar_gun: 60,
    },
    sans: { yuksek: 0.65, orta: 0.4 }, // şans etiketinin sınırları
  },
  // ŞAG (11.12): gerçek Martı TAG gibi komisyon yok, paket alınır (fiyatlar KARARLAR'da, gerçek).
  sag: {
    en_eski_model_yili: 2005,
    inceleme_dk: 1440, // başvuru 1 oyun günü sonra onaylanır
    paketler: {
      uc_saat: { ad: "3 saatlik", dk: 180, kurus: 350_00 },
      gunluk: { ad: "Günlük", dk: 1440, kurus: 1_000_00 },
      haftalik: { ad: "Haftalık", dk: 10_080, kurus: 5_000_00 },
    } as Record<string, { ad: string; dk: number; kurus: number }>,
    km_kurus: 33_00, // km başına ŞAG ücreti
    en_az_kurus: 200_00,
    oran: 0.75, // müsaitken gelen yolcunun ŞAG'dan gelme ihtimali (kalanı korsan)
    bekleme_carpani: 0.6, // müsaitken yolcu daha sık gelir
    puan_agirliklari: [[5, 80], [4, 16], [3, 4]] as [number, number][],
  },
  // Şirketim uygulaması: kaç günlük defter, kaç bitmiş araba, kaç yolculuk gösterilir.
  sirketim: { gun_sayisi: 30, biten_araba: 30, yolculuk: 300 },
  zaman: {
    hiz: 60, // gerçek 1 saniye = oyunda kaç saniye
    baslangic_saati: 9, // ilk gün kaçta başlar
    utc_farki_saat: 3, // Türkiye: UTC+3
  },
  // 2x hızlandırma (10.12 kararı): oyuncunun bütün oyun saati çarpan kadar hızlı akar, jetonla.
  hizlandirma: {
    carpan: 2,
    jeton_dk: 5, // 1 jeton = gerçekte bu kadar dakika hızlandırma
    baslangic_jeton: 10,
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
  // Şoförler ve iş ilanı (10.12 kararları).
  sofor: {
    // Günlük piyasa maaşı: taksi şoförü aylık ortalaması 66.200 TL (eleman.net, 2026) / 30.
    piyasa_maasi_kurus: 2_200_00,
    bizim_pay: 0.33, // ortak şoförde gün sonu net kazancın bizde kalan kısmı
    aday_sayisi: [5, 20] as [number, number], // iş arayanlar listesi, her oyun günü rastgele
    ozellik_sayisi: [2, 4] as [number, number],
    // Özellik çekilişinde tür ağırlıkları; Saf ayrı.
    iyi_agirlik: 0.5,
    kotu_agirlik: 0.4,
    saf_agirlik: 0.1,
    gizli_ihtimal: 0.6, // kötü bir özelliğin CV'de gizli olma ihtimali
    yas: [21, 62] as [number, number],
    kadin_orani: 0.15,
    ortak_ihtimal: 0.45, // adayın ortaklık istemesi
    deneyim_abartma: { ihtimal: 0.2, yil: [2, 8] as [number, number] },
    // CV'deki maaş beklentisi: piyasa × deneyim × görünen iyi özellikler × Saf × küçük oynama
    maas: {
      deneyim_yil_basi: 0.015,
      deneyim_tavan: 0.3,
      iyi_ozellik: [0.10, 0.20] as [number, number],
      saf_carpani: 0.7,
      oynama: [0.9, 1.1] as [number, number],
      yuvarla_kurus: 50_00,
    },
    // Özellik etkileri
    hizli_carpan: 0.85, // Hızlı ve Hız tutkunu: yolculuk süresi
    tutumlu_carpan: 0.85, // yakıt
    guler_yuz: { ihtimal: 0.4, oran: [0.05, 0.15] as [number, number] },
    asabi_kavga: 0.05, // kavga çıkarsa yolcu ödemeden iner
    kaza: { normal: 0.005, sakar: 0.04, hasar_kurus: [5_000_00, 40_000_00] as [number, number] },
    // Hız tutkunu cezası polis (çevirme) sistemi gelene kadar kapalı (Orhun, 10.12): oyunda polis yokken ceza çıkmasın.
    ceza: { ihtimal: 0, kurus: [2_000_00, 5_000_00] as [number, number] },
    cebe: { normal: [0, 0.05] as [number, number], acgozlu: [0.10, 0.25] as [number, number] },
    saf_kandirilma: { ihtimal: 0.1, oran: 0.5 },
    acgozlu_acilma_gunu: 3, // Açgözlü kaçıncı iş gününde ortaya çıkar
    zam: { her_gun: 10, oran: [0.10, 0.20] as [number, number] }, // Sadık olmayan maaşlı
    // Oyuncu uzun süre girmeyince araba başına en fazla bu kadar gerçek yolculuk yürütülür;
    // kalan süre şoförün son yolculuklarının ortalamasıyla özetlenir.
    gercek_yolculuk_siniri: 2,
    ozet_gecmis: 10, // ortalama için bakılan son yolculuk sayısı
    // Geçmişi olmayan şoförün özet ortalaması (oyun dakikası, kuruş, litre)
    ozet_varsayilan: { dongu_dk: 75, ucret_kurus: 1_200_00, yakit_l: 1.6 },
    yeniden_dene_dk: 30, // yakıt parası yetmezse ya da rota bulunamazsa
    ilan: {
      sure_gun: 1,
      temel_basvuru: 6, // piyasa maaşında beklenen başvuru
      en_cok_basvuru: 25,
      en_az_basvuru: 1,
    },
    erkek_adlari: [
      "Ahmet", "Mehmet", "Mustafa", "Ali", "Hüseyin", "Hasan", "İbrahim", "Murat", "Emre", "Burak",
      "Can", "Kerem", "Oğuz", "Serkan", "Volkan", "Yusuf", "Ömer", "Eren", "Barış", "Tolga",
      "Cengiz", "Recep", "Halil", "Kadir", "Erkan", "Sinan", "Levent", "Gökhan", "Metin", "Selim",
    ],
    kadin_adlari: [
      "Ayşe", "Fatma", "Emine", "Zeynep", "Elif", "Merve", "Büşra", "Esra", "Selin", "Derya",
      "Gamze", "Ceren", "Ebru", "Hülya", "Sevgi", "Nur", "İrem", "Damla", "Ece", "Pınar",
    ],
  },
  teklif: {
    // Acil hasta (13.12): hastaneye gider, ücretin bir kısmını öder, onur kazandırır.
    acil: { ihtimal: 0.07, ucret_carpani: 0.5 },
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
