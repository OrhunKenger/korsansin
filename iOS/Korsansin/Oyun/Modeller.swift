import CoreLocation
import Foundation
import SwiftUI

// Sunucunun ("oyun" fonksiyonu) döndüğü durum. Alan adları sunucudakiyle aynı.

struct OyunDurumu: Decodable, Equatable {
    let sunucuAn: Date
    let zaman: Zaman
    let paraKurus: Int
    let arac: Konum
    let sonrakiTeklifAn: Date
    let yakit: Yakit?  // arabasızken yok
    let kiralama: Kiralama?
    let gidis: Gidis?  // rent a car şubesine gidiş
    let yolculuk: Yolculuk?
    /// Oyuncunun sürmediği aktif kiralamalar: şoförlü ya da boşta.
    let filo: [Kiralama]?
    /// Şoförlü arabalardan birinde bir sonraki olay (yolculuk bitişi, yeni iş): durum o an yenilenir.
    let filoSonrakiAn: Date?
    /// Ayrılmamış şoförler (çalışan ve araba bekleyen).
    let soforler: [Sofor]?
    /// Kapanan günlerin raporu; görülünce silinir.
    let gunRaporu: GunRaporu?
    /// ŞAG hesabı (yoksa durum "yok").
    let sag: SagDurumu?
    /// Onur (-100…100) ve bölgesi.
    let onur: OnurOzeti?
    /// Ehliyete el konduysa iade anı.
    let ehliyet: EhliyetDurumu?
    /// Üye olunan korsan durağı.
    let durak: DurakUyeligi?
    /// Yolcu nereden gelebilir: durak üyeliği, ŞAG'da müsaitlik.
    let yolcuKaynagi: YolcuKaynagi?
    /// Durağın haber verdiği, haritada görünen çevirmeler.
    let cevirmeler: [HaritaCevirmesi]?
    /// Henüz gösterilmemiş bildirimler (eskiden yeniye).
    let bildirimler: [Bildirim]?
    let okunmamisMesaj: Int?
    /// 2x hızlandırma: jeton ve kalan süre.
    let hizlandirma: Hizlandirma?
    /// Bir sonraki olay (çevirme geçişi, haber, kira uyarısı, ceza, ehliyet iadesi): durum o an yenilenir.
    let sonrakiOlayAn: Date?

    var filoListesi: [Kiralama] { filo ?? [] }
    var soforListesi: [Sofor] { soforler ?? [] }
    var bostakiArabalar: [Kiralama] { filoListesi.filter { $0.kullanan == "bos" } }
    var bekleyenSoforler: [Sofor] { soforListesi.filter { $0.durum == "bekliyor" } }

    struct Hizlandirma: Decodable, Equatable {
        let jeton: Int
        let jetonDk: Int  // 1 jeton = gerçekte kaç dakika
        let carpan: Double
        let kalanMs: Double  // gerçek; 0 ise kapalı
    }

    /// Arabanın deposu ve yakıtın fiyatı (sunucudaki ayardan).
    struct Yakit: Decodable, Equatable {
        let litre: Double
        let depoL: Double
        let tur: String  // motorin, benzin, lpg, elektrik
        let fiyatKurus: Int  // litre (elektrikte kWh) başına
        let model: String

        var oran: Double { depoL > 0 ? min(1, max(0, litre / depoL)) : 0 }
        var bos: Double { max(0, depoL - litre) }
        var ad: String {
            ["motorin": "Motorin", "benzin": "Benzin", "lpg": "LPG", "elektrik": "Elektrik"][tur] ?? tur
        }
    }

    struct Zaman: Decodable, Equatable {
        let toplamDakika: Int  // sunucuAn'daki oyun dakikası (ilk gün 00:00'dan beri)
        let ilkTarih: String  // YYYY-MM-DD
        let hiz: Double  // gerçek 1 sn = oyunda kaç sn
        let metin: String
    }
}

// MARK: - Rent a car

struct FirmaOzeti: Decodable, Equatable, Hashable {
    let id: Int
    let ad: String
    let renk: String  // #RRGGBB
    let buyuk: Bool
    let turler: [String]

    var renkDegeri: Color { Color(hex: renk) }
}

struct SubeOzeti: Decodable, Equatable, Hashable, Identifiable {
    let id: Int
    let ilce: String
    let enlem: Double
    let boylam: Double
    let mesafeM: Double?
    let firma: FirmaOzeti
    var koordinat: CLLocationCoordinate2D { .init(latitude: enlem, longitude: boylam) }
}

struct ModelOzeti: Decodable, Equatable, Hashable {
    let id: Int
    let ad: String
    let sinif: String  // ekonomi, orta, luks
    let yakit: String  // motorin, benzin, lpg, elektrik
    let hibrit: Bool
    let depo: Double
    let karma: Double
    let konfor: Int
    let dayaniklilik: Int

    var yakitAdi: String {
        let ad = ["motorin": "Dizel", "benzin": "Benzin", "lpg": "LPG", "elektrik": "Elektrik"][yakit] ?? yakit
        return hibrit ? "\(ad) hibrit" : ad
    }
    var sinifAdi: String { ["ekonomi": "Ekonomi", "orta": "Orta", "luks": "Lüks"][sinif] ?? sinif }
    /// "4,4 L/100 km" ya da "16,9 kWh/100 km"
    var tuketimMetni: String {
        let s = String(format: "%.1f", karma).replacingOccurrences(of: ".", with: ",")
        return yakit == "elektrik" ? "\(s) kWh/100 km" : "\(s) L/100 km"
    }
}

/// Oyuncunun aktif kiralaması. Sürdüğü araba "kiralama"da gelir (filo alanları boş);
/// şoförlü ve boştaki arabalar "filo"da, konum, yakıt, şoför ve süren yolculukla.
struct Kiralama: Decodable, Equatable, Identifiable {
    let id: String
    var plaka: String?
    let model: ModelOzeti
    let yil: Int
    let km: Int
    let renk: String?
    let tur: String  // sabit | pay
    let gunlukKurus: Int
    let gunlukTabanKurus: Int
    let payOrani: Double
    let gun: Int
    let baslangic: Date
    let bitis: Date
    let sube: SubeOzeti
    let indirimler: [[Double]]
    let enCokGun: Int
    // Filo alanları
    var kullanan: String?  // sofor | bos (sürülen arabada yok)
    var enlem: Double?
    var boylam: Double?
    var yakitL: Double?
    var sonrakiIsAn: Date?
    var sofor: Sofor?
    var bugun: BugunkuDefter?
    var yolculuk: SoforYolculugu?

    var payli: Bool { tur == "pay" }
    var bosta: Bool { kullanan == "bos" }
    var soforlu: Bool { kullanan == "sofor" }
    var koordinat: CLLocationCoordinate2D? {
        guard let enlem, let boylam else { return nil }
        return .init(latitude: enlem, longitude: boylam)
    }
    var renkAdi: String {
        ["beyaz": "Beyaz", "gri": "Gri", "siyah": "Siyah", "gumus": "Gümüş",
         "lacivert": "Lacivert", "kirmizi": "Kırmızı"][renk ?? "beyaz"] ?? "Beyaz"
    }
    /// Uzatılabilecek en çok gün (sunucu: toplam en çok gün × 2).
    var enCokUzatma: Int { max(0, enCokGun * 2 - gun) }

    func uzatmaTutari(_ ekGun: Int) -> Int {
        payli ? 0 : Indirim.toplam(gunluk: gunlukTabanKurus, gun: ekGun, kademeler: indirimler)
    }
}

// MARK: - Şoförler

/// İşe alınmış şoför (oyuncunun gördüğü: açık özellikler).
struct Sofor: Decodable, Equatable, Identifiable {
    let id: String
    let ad: String
    let yas: Int
    let cinsiyet: String
    let yuz: String?  // görsel adresi; yoksa baş harf
    let deneyim: Int
    let isTuru: String  // maas | ortak
    let maasKurus: Int  // maaşlıda günlük
    let ozellikler: [String]
    let durum: String  // calisiyor | bekliyor | ayrildi
    let kiralamaId: String?
    let zamIstegiKurus: Int?
    let iseBaslamaGunu: Int
    // Şoförlerim listesinde
    var ayrilmaNedeni: String?
    var defter: [SoforGunu]?

    var maasli: Bool { isTuru == "maas" }
}

/// İş arayan ya da ilana başvuran: CV.
struct Aday: Decodable, Equatable, Identifiable {
    let anahtar: String
    let ad: String
    let yas: Int
    let cinsiyet: String
    let yuz: String?
    let deneyim: Int
    let isTuru: String
    let maasKurus: Int
    let ozellikler: [String]
    let geldiAn: Date?
    var id: String { anahtar }
    var maasli: Bool { isTuru == "maas" }
}

struct AdayListesi: Decodable, Equatable {
    let gun: Int
    let piyasaMaasiKurus: Int
    let bizimPay: Double
    let adaylar: [Aday]
}

struct IsIlani: Decodable, Equatable, Identifiable {
    let id: String
    let isTuru: String
    let maasKurus: Int
    let baslangic: Date
    let bitis: Date
    let acik: Bool
    let basvurular: [Aday]
    let basvuruSayisi: Int
}

struct IlanListesi: Decodable, Equatable {
    let piyasaMaasiKurus: Int
    let bizimPay: Double
    let ilanlar: [IsIlani]
}

struct SoforListesi: Decodable, Equatable {
    let gun: Int
    let bizimPay: Double
    let soforler: [Sofor]
}

/// Şoförün bir oyun günlük defteri (kuruş).
struct SoforGunu: Decodable, Equatable, Identifiable {
    let gun: Int
    let yolculuk: Int
    let gelir: Int
    let bahsis: Int
    let yakit: Int
    let hasar: Int
    let ceza: Int
    let firmaPayi: Int
    let kira: Int
    let kavga: Int
    let kaza: Int
    let maas: Int
    let oyuncuPayi: Int?
    let soforPayi: Int?
    let kapandi: Bool
    var id: Int { gun }
}

struct BugunkuDefter: Decodable, Equatable {
    let yolculuk: Int
    let gelir: Int
}

/// Şoförlü arabanın yolculuğu: zamanlar önceden belli, harita rotada yürütür.
struct SoforYolculugu: Decodable, Equatable {
    let id: String
    let yolcuAdi: String
    let alis: Yer
    let varis: Yer
    let alisaRota: Rota
    let yolculukRota: Rota
    let ucretKurus: Int
    let baslangicAn: Date
    let alisAn: Date
    let bitisAn: Date
}

struct GunRaporu: Decodable, Equatable {
    let gunler: [Int]  // [ilk, son]
    let satirlar: [Satir]
    let toplamBizim: Int

    struct Satir: Decodable, Equatable, Identifiable {
        let soforId: String
        let ad: String
        let isTuru: String
        let gelir: Int
        let bizim: Int
        let sofor: Int
        let ayrildi: String?
        var id: String { soforId }
    }
}

/// Şoför özelliklerinin adı, simgesi ve türü (iyi, kötü, ikisi arası).
enum Ozellik {
    enum Tur { case iyi, kotu, notr }

    static let bilgiler: [String: (ad: String, simge: String, tur: Tur)] = [
        "durust": ("Dürüst", "checkmark.seal.fill", .iyi),
        "hizli": ("Hızlı", "hare.fill", .iyi),
        "sadik": ("Sadık", "heart.fill", .iyi),
        "tutumlu": ("Tutumlu", "leaf.fill", .iyi),
        "guler_yuzlu": ("Güler yüzlü", "face.smiling.fill", .iyi),
        "dikkatli": ("Dikkatli", "eye.fill", .iyi),
        "acgozlu": ("Açgözlü", "banknote.fill", .kotu),
        "asabi": ("Asabi", "flame.fill", .kotu),
        "sakar": ("Sakar", "car.side.rear.and.collision.and.car.side.front", .kotu),
        "hiz_tutkunu": ("Hız tutkunu", "gauge.with.dots.needle.100percent", .kotu),
        "saf": ("Saf", "cloud.fill", .notr),
    ]

    static func ad(_ o: String) -> String { bilgiler[o]?.ad ?? o }
    static func simge(_ o: String) -> String { bilgiler[o]?.simge ?? "circle.fill" }
    static func tur(_ o: String) -> Tur { bilgiler[o]?.tur ?? .notr }
}

/// Uzun kiralama indirimi (sunucudaki toplamTutar ile aynı hesap).
enum Indirim {
    static func oran(_ gun: Int, _ kademeler: [[Double]]) -> Double {
        kademeler.filter { Double(gun) >= $0[0] }.last?[1] ?? 0
    }

    /// gün başı × gün × (1 − indirim), 1 TL'ye yuvarlı.
    static func toplam(gunluk: Int, gun: Int, kademeler: [[Double]]) -> Int {
        Int((Double(gunluk * gun) * (1 - oran(gun, kademeler)) / 100).rounded()) * 100
    }
}

/// Şubeye gidiş: araba rotada yürür, giderken yolcu gelmez.
struct Gidis: Decodable, Equatable {
    let sube: SubeOzeti
    let rota: Rota
    let baslangicAn: Date
}

struct SubeListesi: Decodable { let subeler: [SubeOzeti] }

struct Ilan: Decodable, Equatable, Hashable, Identifiable {
    let no: Int
    let model: ModelOzeti
    let yil: Int
    let km: Int
    let tur: String  // sabit | pay
    let gunlukKurus: Int  // sabitte gün başı (indirimsiz); payda 0
    let payOrani: Double
    let renk: String?
    var id: Int { no }
}

struct SubeIlanlari: Decodable, Equatable {
    let sube: SubeOzeti
    let yerinde: Bool  // oyuncu şubede: şube fiyatı
    let indirimler: [[Double]]  // [en az gün, oran]
    let enCokGun: Int
    let ilanlar: [Ilan]

    func indirim(_ gun: Int) -> Double { Indirim.oran(gun, indirimler) }

    func toplam(_ ilan: Ilan, gun: Int) -> Int {
        ilan.tur == "sabit" ? Indirim.toplam(gunluk: ilan.gunlukKurus, gun: gun, kademeler: indirimler) : 0
    }
}

extension Color {
    /// "#1F5FBF" → renk
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt64(s, radix: 16) ?? 0x888888
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}

struct Konum: Decodable, Equatable {
    let enlem: Double
    let boylam: Double
    var koordinat: CLLocationCoordinate2D { .init(latitude: enlem, longitude: boylam) }
}

struct Yer: Decodable, Equatable {
    let ad: String
    let tur: String
    let enlem: Double
    let boylam: Double
    var koordinat: CLLocationCoordinate2D { .init(latitude: enlem, longitude: boylam) }
}

struct Rota: Decodable, Equatable {
    let noktalar: [[Double]]  // [enlem, boylam]
    let sureler: [Double]  // her nokta arası, oyun dakikası
    let oranlar: [Double]?  // her nokta arası trafik: hız / boş yol hızı (1 = akıcı)
    let mesafeM: Double
    let sureDk: Double
    let yakitL: Double?  // bu yolda yakılacak yakıt

    var koordinatlar: [CLLocationCoordinate2D] {
        noktalar.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
    }
}

/// Haritadaki trafik katmanı: oyun saatindeki her ~1 km'lik karenin yoğunluğu.
struct TrafikVerisi: Decodable, Equatable {
    let anahtar: String  // "mevsim|gün|saat"
    let kareler: [String: Double]  // geohash -> hız / boş yol hızı
}

/// Trafik yoğunluğunun renk sınıfı (harita ve rota aynı eşikleri kullanır).
enum TrafikSinifi: Int {
    case akici, yavas, yogun, sikisik

    init(oran: Double) {
        switch oran {
        case 0.8...: self = .akici
        case 0.6..<0.8: self = .yavas
        case 0.4..<0.6: self = .yogun
        default: self = .sikisik
        }
    }
}

struct Yolculuk: Decodable, Equatable, Identifiable {
    let id: String
    let durum: String
    let yolcuAdi: String
    let alis: Yer
    let varis: Yer
    let alisaRota: Rota
    let yolculukRota: Rota
    let ucretKurus: Int
    var kaynak: String?  // korsan | sag
    let teklifBitis: Date
    let kabulAn: Date?
    let alisAn: Date?
    var acil: Bool?  // acil hasta: hastaneye, ücretin yarısı, onur kazandırır
    var acilOnur: Int?
    var durakPayiKurus: Int?
    var durakPayiOrani: Double?
    var cevirme: YolculukCevirmesi?

    var sagdan: Bool { kaynak == "sag" }
    var acilHasta: Bool { acil == true }
    var durduruldu: Bool { durum == "durduruldu" }

    /// Yolcuya gidiş + yolcuyla gidiş toplam yakıtı.
    var yakitL: Double { (alisaRota.yakitL ?? 0) + (yolculukRota.yakitL ?? 0) }
}

enum Bicim {
    /// 10763_00 kuruş → "10.763 ₺"
    /// kurusla: 85_80 → "85,80 ₺" (yakıt fiyatı gibi)
    static func para(_ kurus: Int, kurusla: Bool = false) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "tr_TR")
        f.minimumFractionDigits = kurusla ? 2 : 0
        f.maximumFractionDigits = kurusla ? 2 : 0
        let deger = kurusla ? Double(kurus) / 100 : Double(kurus / 100)
        return "\(f.string(from: NSNumber(value: deger)) ?? "\(deger)") ₺"
    }

    static func km(_ metre: Double) -> String {
        metre < 1000 ? "\(Int(metre)) m" : String(format: "%.1f km", metre / 1000).replacingOccurrences(of: ".", with: ",")
    }

    /// 38.4 → "38,4 L"
    static func litre(_ l: Double) -> String {
        String(format: l < 10 ? "%.1f L" : "%.0f L", l).replacingOccurrences(of: ".", with: ",")
    }

    /// 60700 → "60.700 km"
    static func kmSayisi(_ km: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "tr_TR")
        return "\(f.string(from: NSNumber(value: km)) ?? "\(km)") km"
    }

    /// Oyun dakikası → "3 gün 4 sa" / "5 sa 10 dk" / "12 dk"
    static func sure(_ dk: Double) -> String {
        let d = max(0, Int(dk.rounded(.down)))
        if d >= 1440 { return "\(d / 1440) gün \(d % 1440 / 60) sa" }
        return dakika(Double(d))
    }

    static func dakika(_ dk: Double) -> String {
        let d = max(0, Int(dk.rounded(.up)))
        return d < 60 ? "\(d) dk" : "\(d / 60) sa \(d % 60) dk"
    }
}

extension JSONDecoder {
    /// Sunucu: snake_case alanlar, ISO tarihler (Postgres mikro saniyeli de olabilir).
    static let oyun: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { decoder in
            let metin = try decoder.singleValueContainer().decode(String.self)
            if let t = TarihOkuyucu.oku(metin) { return t }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Tarih okunamadı: \(metin)"))
        }
        return d
    }()
}

enum TarihOkuyucu {
    private static let kesirli: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let duz: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func oku(_ metin: String) -> Date? {
        // "…:50.557123+00:00" → kesir 3 haneye indirilir.
        var m = metin
        if let nokta = m.firstIndex(of: "."),
           let son = m[nokta...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" }) {
            let kesir = m[m.index(after: nokta)..<son]
            if kesir.count > 3 {
                m.replaceSubrange(m.index(after: nokta)..<son, with: kesir.prefix(3))
            }
        }
        return kesirli.date(from: m) ?? duz.date(from: m)
    }
}

// MARK: - ŞAG

struct SagDurumu: Decodable, Equatable {
    let durum: String  // yok | inceleniyor | onayli | reddedildi
    var adSoyad: String?
    var kiralamaId: String?
    var plaka: String?
    var belgeler: SagBelgeleri?
    var basvuruAn: Date?
    var onayAn: Date?
    var paketTuru: String?
    var paketBitis: Date?
    var musait: Bool?
    var aktif: Bool?
    var kayitliArabada: Bool?
    var puan: Double?
    var puanSayisi: Int?
    var bugun: Bugun?
    let paketler: [Paket]
    let enEskiModelYili: Int

    struct Bugun: Decodable, Equatable {
        let yolculuk: Int
        let kazancKurus: Int
    }

    struct Paket: Decodable, Equatable, Identifiable {
        let id: String
        let ad: String
        let dk: Int
        let kurus: Int
    }

    var onayli: Bool { durum == "onayli" }
    var paketVar: Bool { paketBitis != nil }
}

struct SagBelgeleri: Decodable, Equatable {
    let ehliyet: Ehliyet
    let ruhsat: Ruhsat
    let sabika: Sabika

    struct Ehliyet: Decodable, Equatable {
        let soyadi: String
        let adi: String
        let dogum: String
        let verilis: String
        let gecerlilik: String
        let veren: String
        let tc: String
        let belgeNo: String
        let siniflar: String
    }

    struct Ruhsat: Decodable, Equatable {
        let plaka: String
        let ilkTescil: String
        let tescil: String
        let marka: String
        let tip: String
        let modelYili: Int
        let renk: String
        let sasi: String
        let motor: String
        let sahibi: String
        let kullanim: String
        let seri: String
    }

    struct Sabika: Decodable, Equatable {
        let adSoyad: String
        let tc: String
        let sonuc: String
        let belgeNo: String
        let tarih: String
        let dogrulama: String
    }
}

// MARK: - Onur, durak, çevirme, bildirim (13.12)

struct OnurOzeti: Decodable, Equatable {
    let deger: Int
    let bolge: String
    let bolgeNo: Int  // 0 Belalı … 4 Mert
}

struct EhliyetDurumu: Decodable, Equatable {
    let iadeAn: Date
}

struct DurakUyeligi: Decodable, Equatable {
    let durakId: Int
    let ad: String
    let semt: String
    let ilce: String
    let lakap: String
    let komisyon: Double
    let yogunluk: Int
    let bitis: Date?  // kirasız durakta yok
}

struct YolcuKaynagi: Decodable, Equatable {
    let durak: Bool
    let sag: Bool
    var hicbiri: Bool { !durak && !sag }
}

struct HaritaCevirmesi: Decodable, Equatable, Identifiable {
    let id: String
    let tur: String  // kopru | gise | anayol | havalimani | sokak | alkol | huzur
    let ad: String
    let enlem: Double
    let boylam: Double
    let acik: Bool  // kuruldu mu (yoksa birazdan kurulacak)
    let baslangic: String  // "07:30"
    let bitis: String  // "10:00"
    let haberci: String
    var koordinat: CLLocationCoordinate2D { .init(latitude: enlem, longitude: boylam) }
}

struct Bildirim: Decodable, Equatable, Identifiable {
    let id: Int
    let an: Date
    let tur: String  // mesaj | polis | onur | rentacar | ehliyet | cevirme_sonuc
    let gonderen: String
    let metin: String
    let veri: Veri?

    struct Veri: Decodable, Equatable {
        var sonuc: String?  // gecti | kontrol | ceza | kurtuldu | yakalandi
        var kalemler: [Kalem]?
        var toplamKurus: Int?
        var ehliyetGun: Int?
        var degisim: Int?
        var onur: Int?
        var bolge: String?
        var bolgeDegisti: Bool?
        var durakId: Int?
        var kurus: Int?
    }
}

struct Kalem: Decodable, Equatable, Hashable {
    let ad: String
    let kurus: Int
}

/// Yolculuğun çevirme bilgisi: rotadaki bilinen çevirmeler, dolaşma, polis durdurduysa kart.
struct YolculukCevirmesi: Decodable, Equatable {
    let uyari: [Uyari]
    let dolasEkDk: Int?
    let dolasildi: Bool
    let gecisler: [Gecis]
    let durdurma: Durdurma?

    struct Uyari: Decodable, Equatable, Hashable {
        let ad: String
        let asama: String  // alisa | yolculuk
    }

    struct Gecis: Decodable, Equatable {
        let id: String
        let ad: String
        let enlem: Double
        let boylam: Double
        let dk: Double  // ayağın başından oyun dakikası
        let asama: String
    }

    struct Durdurma: Decodable, Equatable {
        let tur: String
        let ad: String
        let enlem: Double
        let boylam: Double
        let an: Date
        let polisIstedi: Int?
        let sorgu: Sorgu?
        let secenekler: [Secenek]
        var koordinat: CLLocationCoordinate2D { .init(latitude: enlem, longitude: boylam) }

        func secenek(_ id: String) -> Secenek? { secenekler.first { $0.id == id } }
    }

    struct Sorgu: Decodable, Equatable {
        let sorular: [Soru]
        struct Soru: Decodable, Equatable, Hashable {
            let soru: String
            let secenekler: [String]
        }
    }

    struct Secenek: Decodable, Equatable, Identifiable {
        let id: String  // akraba | rusvet | kac | dogru
        let ad: String
        let sans: Double?
        let sansEtiketi: String?
        let onur: Int
        let yakalanirsa: Yakalanirsa
        let tutarlar: [Tutar]?
    }

    struct Yakalanirsa: Decodable, Equatable {
        let kurus: Int
        let ehliyetGun: Int
    }

    struct Tutar: Decodable, Equatable, Identifiable {
        let kurus: Int
        let sans: Double
        let istedi: Bool
        let sansEtiketi: String
        let yetiyor: Bool
        var id: String { "\(kurus)-\(istedi)" }
    }
}

// MARK: İnternet (Bulsana) ve Mesajlar

struct AramaSonucu: Decodable, Equatable {
    let sorgu: String
    let sonuclar: [Sonuc]

    struct Sonuc: Decodable, Equatable, Identifiable {
        let durakId: Int
        let baslik: String
        let site: String
        let ozet: String
        var id: Int { durakId }
    }
}

struct DurakSayfasi: Decodable, Equatable, Identifiable {
    let id: Int
    let ad: String
    let ilce: String
    let semt: String
    let site: String
    let ilan: String
    let buyukluk: Int  // 1-3: çevirme haberi gücü
    let yogunluk: Int  // 1-5
    let guvenilirlik: Int  // 1-5
    let komisyon: Double
    let kirasiz: Bool
    let kiralar: [Kira]
    let enAzOnur: Int?
    let enAzOnurBolge: String?
    let sahip: Sahip
    let uye: Bool

    struct Kira: Decodable, Equatable, Identifiable {
        let id: String  // gunluk | haftalik | aylik
        let ad: String
        let gun: Int
        let kurus: Int
    }

    struct Sahip: Decodable, Equatable {
        let ad: String
        let lakap: String
        let yas: Int
        let memleket: String
        let kisilik: String
        let gecmis: String
        let yuz: String?

        var kisilikAdi: String {
            ["babacan": "Babacan", "sert": "Sert", "kurnaz": "Kurnaz", "şakacı": "Şakacı", "sakin": "Sakin",
             "geveze": "Geveze"][kisilik] ?? kisilik.capitalized
        }
    }
}

struct SohbetListesi: Decodable, Equatable {
    let sohbetler: [Sohbet]

    struct Sohbet: Decodable, Equatable, Identifiable {
        let durakId: Int
        let durak: String
        let lakap: String
        let yuz: String?
        let sonMesaj: String
        let sonAn: Date
        let okunmamis: Int
        let uye: Bool
        var id: Int { durakId }
    }
}

struct SohbetDizisi: Decodable, Equatable {
    let durak: DurakSayfasi
    let mesajlar: [Mesaj]
    let eylemler: [Eylem]
    let uyelik: Uyelik?
    let baskaDurak: String?
    var paraKurus: Int?

    struct Mesaj: Decodable, Equatable, Identifiable {
        let id: Int
        let an: Date
        let kimden: String  // sahip | oyuncu
        let metin: String
        var benim: Bool { kimden == "oyuncu" }
    }

    struct Eylem: Decodable, Equatable, Hashable {
        let id: String  // sartlar | katil | uzat | ayril
        let metin: String
        let periyot: String?
        let kurus: Int?
    }

    struct Uyelik: Decodable, Equatable {
        let periyot: String
        let bitis: Date?
    }
}

struct OnurSayfasi: Decodable, Equatable {
    let deger: Int
    let bolge: String
    let bolgeNo: Int
    let bolgeler: [Bolge]
    let etkiler: Etkiler
    let gecmis: [Kayit]
    /// Onuru ne artırır, ne düşürür (en çok artırandan en çok düşürene).
    let kurallar: [Kural]?

    struct Kural: Decodable, Equatable, Identifiable {
        let sebep: String
        let ad: String
        let degisim: Int
        var id: String { sebep }
    }

    struct Bolge: Decodable, Equatable, Hashable {
        let ad: String
        let alt: Int
    }

    struct Etkiler: Decodable, Equatable {
        let polisYuzde: Int
        let sagBesYildizYuzde: Int
    }

    struct Kayit: Decodable, Equatable, Identifiable {
        let an: Date
        let degisim: Int
        let onur: Int
        let sebep: String
        let metin: String
        var id: String { "\(an.timeIntervalSince1970)|\(metin)" }
    }
}

extension Bicim {
    /// "19:00" → "19:00'a kadar" (Türkçe okunuşa göre ek: on dokuz → 'a, yirmi → 'ye, on üç → 'e).
    static func saateKadar(_ saat: String) -> String { "\(saat)\(saatEki(saat)) kadar" }

    static func saatEki(_ saat: String) -> String {
        let p = saat.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return "'e" }
        let n = p[1] != 0 ? p[1] : p[0]
        let birler = ["'a", "'e", "'ye", "'e", "'e", "'e", "'ya", "'ye", "'e", "'a"]  // sıfır, bir … dokuz
        let onlar = ["'a", "'a", "'ye", "'a", "'a", "'ye"]  // sıfır, on, yirmi, otuz, kırk, elli
        return n % 10 != 0 ? birler[n % 10] : onlar[min(5, n / 10)]
    }
}
