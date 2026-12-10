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

/// Oyuncunun aktif kiralaması.
struct Kiralama: Decodable, Equatable {
    let id: String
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

    var payli: Bool { tur == "pay" }
    /// Uzatılabilecek en çok gün (sunucu: toplam en çok gün × 2).
    var enCokUzatma: Int { max(0, enCokGun * 2 - gun) }

    func uzatmaTutari(_ ekGun: Int) -> Int {
        payli ? 0 : Indirim.toplam(gunluk: gunlukTabanKurus, gun: ekGun, kademeler: indirimler)
    }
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
    let teklifBitis: Date
    let kabulAn: Date?
    let alisAn: Date?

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
