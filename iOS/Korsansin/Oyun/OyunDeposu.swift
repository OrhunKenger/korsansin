import CoreLocation
import Foundation
import SwiftUI

/// Oyunun telefondaki durumu. Kural yok: her şey sunucudan gelir, burada sadece gösterilir.
/// Oyun saati sunucudan alınan andan itibaren telefonda akar (gerçek 1 sn = oyunda 1 dk).
@MainActor
final class OyunDeposu: ObservableObject {
    @Published private(set) var durum: OyunDurumu?
    @Published private(set) var isleniyor = false
    @Published private(set) var hata: Hata?
    @Published private(set) var kazanc: Kazanc?
    /// Şubeye gidiş bitip araba şubeye varınca bir kere dolar: şubenin arabaları açılır.
    @Published var varilanSube: SubeOzeti?
    /// Haritadaki trafik katmanı; oyun saati her saat başı değiştikçe yenilenir.
    @Published private(set) var trafik: TrafikVerisi?
    private var trafikSaati: Int?
    private var trafikDeneme = Date.distantPast

    struct Hata: Equatable { let id = UUID(); let mesaj: String }
    struct Kazanc: Equatable { let id = UUID(); let kurus: Int }

    /// Sunucu saati − telefon saati.
    private var fark: TimeInterval = 0
    private var sonrakiDeneme = Date.distantPast

    var sunucuSimdi: Date { Date().addingTimeInterval(fark) }

    // MARK: Aşama

    enum Asama: Equatable {
        case yukleniyor
        case bekleniyor
        case teklif(Yolculuk)
        case yolcuyaGidiliyor(Yolculuk)
        case yolcuyaVarildi(Yolculuk)
        case goturuluyor(Yolculuk)
        case varildi(Yolculuk)
    }

    func asama(_ an: Date) -> Asama {
        guard let d = durum else { return .yukleniyor }
        guard let y = d.yolculuk else { return .bekleniyor }
        switch y.durum {
        case "teklif":
            return .teklif(y)
        case "yolcuya_gidiliyor":
            return gecenDakika(y.kabulAn, an) >= y.alisaRota.sureDk ? .yolcuyaVarildi(y) : .yolcuyaGidiliyor(y)
        case "goturuluyor", "yolcu_arabada":
            return gecenDakika(y.alisAn, an) >= y.yolculukRota.sureDk ? .varildi(y) : .goturuluyor(y)
        default:
            return .bekleniyor
        }
    }

    /// Verilen gerçek andan bu yana geçen oyun dakikası.
    func gecenDakika(_ baslangic: Date?, _ an: Date) -> Double {
        guard let baslangic, let hiz = durum?.zaman.hiz else { return 0 }
        return an.timeIntervalSince(baslangic) * hiz / 60
    }

    // MARK: Oyun saati

    /// Gerçek andaki oyun dakikası (ilk gün 00:00'dan beri, küsuratlı).
    func oyunDakikasi(_ an: Date) -> Double {
        guard let d = durum else { return 0 }
        return Double(d.zaman.toplamDakika) + an.timeIntervalSince(d.sunucuAn) * d.zaman.hiz / 60
    }

    static let aylar = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]

    /// Oyun dakikası → ("17:05", "10 Aralık 2026")
    func saat(_ oyunDakikasi: Double) -> (saat: String, tarih: String) {
        guard let d = durum else { return ("--:--", "") }
        let toplam = Int(oyunDakikasi.rounded(.down))
        let gunIci = ((toplam % 1440) + 1440) % 1440
        let parca = d.zaman.ilkTarih.split(separator: "-").compactMap { Int($0) }
        var tarihMetni = ""
        if parca.count == 3 {
            var takvim = Calendar(identifier: .gregorian)
            takvim.timeZone = TimeZone(identifier: "UTC")!
            if let ilk = takvim.date(from: DateComponents(year: parca[0], month: parca[1], day: parca[2])),
               let t = takvim.date(byAdding: .day, value: toplam / 1440, to: ilk) {
                let c = takvim.dateComponents([.year, .month, .day], from: t)
                tarihMetni = "\(c.day!) \(Self.aylar[c.month! - 1]) \(c.year!)"
            }
        }
        return (String(format: "%02d:%02d", gunIci / 60, gunIci % 60), tarihMetni)
    }

    // MARK: Akış

    /// Uygulama açıkken çalışır: giriş yapar, sırası gelince yeni yolcu ister.
    func calis() async {
        while !Task.isCancelled {
            do {
                try await Sunucu.girisYap()
                break
            } catch {
                hata = Hata(mesaj: "Sunucuya bağlanılamadı.")
                try? await Task.sleep(for: .seconds(3))
            }
        }
        while !Task.isCancelled {
            await gerekirseYenile()
            await gerekirseTrafik()
            try? await Task.sleep(for: .milliseconds(700))
        }
    }

    func yenile() async { await calistir(.durum, sessiz: true) }

    /// Oyun saati yeni bir saate geçince trafik katmanını tazeler.
    private func gerekirseTrafik() async {
        guard durum != nil, Date() >= trafikDeneme else { return }
        let saat = Int(oyunDakikasi(sunucuSimdi) / 60)
        guard saat != trafikSaati else { return }
        trafikDeneme = Date().addingTimeInterval(5)
        if let yeni = try? await Sunucu.trafik() {
            trafikSaati = saat
            if yeni.anahtar != trafik?.anahtar { trafik = yeni }
        }
    }

    private func gerekirseYenile() async {
        guard !isleniyor, Date() >= sonrakiDeneme else { return }
        let simdi = sunucuSimdi
        var gerekli: Bool
        if let d = durum {
            if let g = d.gidis {
                gerekli = gecenDakika(g.baslangicAn, simdi) >= g.rota.sureDk  // şubeye varıldı
            } else if let k = d.kiralama, simdi > k.bitis, d.yolculuk == nil || d.yolculuk?.durum == "teklif" {
                gerekli = true  // kiralama süresi doldu
            } else if d.kiralama == nil {
                gerekli = false  // arabasızken yolcu gelmez
            } else if let y = d.yolculuk {
                gerekli = (y.durum == "teklif" && simdi > y.teklifBitis)  // teklif düştü
                    // Yolcuya varıldı: sunucu yolcuyu kendiliğinden alır, yolculuğun yeni rotası gelir.
                    || (y.durum == "yolcuya_gidiliyor" && gecenDakika(y.kabulAn, simdi) >= y.alisaRota.sureDk)
            } else {
                gerekli = simdi >= d.sonrakiTeklifAn  // yeni yolcu zamanı
            }
            // Şoförlü arabada olay (yolculuk bitti, yeni iş) ya da şoförü olan oyuncuda gün döndü (gün sonu).
            if let f = d.filoSonrakiAn, simdi >= f { gerekli = true }
            // ŞAG: başvuru onaylanma anı ya da paketin bittiği an.
            if let s = d.sag {
                if s.durum == "inceleniyor", let o = s.onayAn, simdi >= o { gerekli = true }
                if let b = s.paketBitis, simdi >= b { gerekli = true }
            }
            if !d.soforListesi.isEmpty, Int(oyunDakikasi(simdi) / 1440) != d.zaman.toplamDakika / 1440 {
                gerekli = true
            }
        } else {
            gerekli = true
        }
        guard gerekli else { return }
        sonrakiDeneme = Date().addingTimeInterval(3)
        await calistir(.durum, sessiz: true)
    }

    // MARK: Oyuncunun tuşları

    func kabulEt() async { await calistir(.kabul) }
    func reddet() async { await calistir(.ret) }

    /// Yakıt alır (tutar kuruş ya da depoyu doldur); başarılıysa true.
    @discardableResult
    func yakitAl(tutarKurus: Int? = nil, doldur: Bool = false) async -> Bool {
        await calistir { try await Sunucu.yakitAl(tutarKurus: tutarKurus, doldur: doldur) }
    }

    func parayiAl() async {
        // Kazanç para farkından: kazançtan pay türündeki kiralamada firmanın payı düşülmüş olur.
        let once = durum?.paraKurus
        if await calistir(.parayiAl), let once, let sonra = durum?.paraKurus {
            kazanc = Kazanc(kurus: sonra - once)
        }
    }

    // MARK: Rent a car

    @discardableResult
    func kirala(subeId: Int, ilanNo: Int, gun: Int, yerinde: Bool, kullanim: String = "ben") async -> Bool {
        await calistir {
            try await Sunucu.kirala(subeId: subeId, ilanNo: ilanNo, gun: gun, yerinde: yerinde, kullanim: kullanim)
        }
    }

    /// kiralamaId yoksa oyuncunun sürdüğü araba.
    @discardableResult
    func uzat(gun: Int, kiralamaId: String? = nil) async -> Bool {
        await calistir { try await Sunucu.uzat(gun: gun, kiralamaId: kiralamaId) }
    }

    /// Boştaki arabaya geçer; eski araba olduğu yerde boşta kalır.
    @discardableResult
    func arabayaGec(_ kiralamaId: String) async -> Bool {
        await calistir { try await Sunucu.arabayaGec(kiralamaId) }
    }

    // MARK: Şoförler

    @discardableResult
    func sagBasvur(adSoyad: String, kiralamaId: String) async -> Bool {
        await calistir { try await Sunucu.sagBasvur(adSoyad: adSoyad, kiralamaId: kiralamaId) }
    }

    func sagPaketAl(_ paket: String) async -> Bool {
        await calistir { try await Sunucu.sagPaketAl(paket) }
    }

    func sagMusait(_ acik: Bool) async -> Bool {
        await calistir { try await Sunucu.sagMusait(acik) }
    }

    func yakitDoldur(_ kiralamaIdler: [String]) async -> Bool {
        await calistir { try await Sunucu.yakitDoldur(kiralamaIdler) }
    }

    func iseAl(_ anahtar: String, kiralamaId: String?) async -> Bool {
        await calistir { try await Sunucu.iseAl(anahtar: anahtar, kiralamaId: kiralamaId) }
    }

    @discardableResult
    func soforAta(_ soforId: String, kiralamaId: String?) async -> Bool {
        await calistir { try await Sunucu.soforAta(soforId: soforId, kiralamaId: kiralamaId) }
    }

    @discardableResult
    func istenCikar(_ soforId: String) async -> Bool {
        await calistir { try await Sunucu.istenCikar(soforId) }
    }

    @discardableResult
    func zamCevap(_ soforId: String, kabul: Bool) async -> Bool {
        await calistir { try await Sunucu.zamCevap(soforId: soforId, kabul: kabul) }
    }

    func raporGoruldu() async { await calistir(.raporGoruldu, sessiz: true) }

    @discardableResult
    func subeyeGit(_ subeId: Int) async -> Bool {
        await calistir { try await Sunucu.subeyeGit(subeId) }
    }

    func gidisiBirak() async { await calistir(.gidisiBirak) }

    /// Sunucu hatasını ekranda gösterir (kiralama ekranlarındaki istekler için).
    func hataGoster(_ error: Error) {
        hata = Hata(mesaj: error.localizedDescription)
    }

    @discardableResult
    private func calistir(_ islem: Sunucu.Islem, sessiz: Bool = false) async -> Bool {
        await calistir(sessiz: sessiz) { try await Sunucu.islem(islem) }
    }

    @discardableResult
    private func calistir(sessiz: Bool = false, _ istek: () async throws -> OyunDurumu) async -> Bool {
        if !sessiz { isleniyor = true }
        defer { if !sessiz { isleniyor = false } }
        let gonderim = Date()
        do {
            let yeni = try await istek()
            let alinma = Date()
            // Gidiş-dönüşün ortası, sunucunun yanıtı hazırladığı an kabul edilir.
            fark = yeni.sunucuAn.timeIntervalSince(gonderim.addingTimeInterval(alinma.timeIntervalSince(gonderim) / 2))
            let eski = durum
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { durum = yeni }
            // Gidiş bitti ve araba şubenin önünde: şubenin arabaları açılsın.
            if let g = eski?.gidis, yeni.gidis == nil,
               RotaIzleyici.mesafe(yeni.arac.koordinat, g.sube.koordinat) < 80 {
                varilanSube = g.sube
            }
            return true
        } catch {
            if !sessiz || durum == nil {
                hata = Hata(mesaj: error.localizedDescription)
            }
            // Durum bozulduysa sunucudan tazelenir.
            if !sessiz, let yeni = try? await Sunucu.islem(.durum) {
                withAnimation { durum = yeni }
            }
            return false
        }
    }
}
