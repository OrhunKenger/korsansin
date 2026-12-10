import Foundation
import Supabase

/// Supabase bağlantısı: anonim giriş ve "oyun" sunucu fonksiyonu.
/// Telefon hiçbir şeyi kendisi hesaplamaz; her işlem sunucuya sorulur.
enum Sunucu {
    static let istemci: SupabaseClient = {
        let bilgi = Bundle.main.infoDictionary ?? [:]
        let adres = URL(string: bilgi["SupabaseAdres"] as? String ?? "")!
        let anahtar = bilgi["SupabaseAnahtar"] as? String ?? ""
        return SupabaseClient(supabaseURL: adres, supabaseKey: anahtar)
    }()

    enum Islem: String {
        case durum, kabul, ret, trafik, subeler, kirala, uzat
        case yakitAl = "yakit_al"
        case yolcuyuAl = "yolcuyu_al"
        case parayiAl = "parayi_al"
        case subeIlanlari = "sube_ilanlari"
        case subeyeGit = "subeye_git"
        case gidisiBirak = "gidisi_birak"
    }

    struct Hata: LocalizedError {
        let mesaj: String
        var errorDescription: String? { mesaj }
    }

    /// Oturum yoksa anonim giriş yapar (oturum anahtar zincirinde saklanır, oyuncu aynı kalır).
    static func girisYap() async throws {
        if (try? await istemci.auth.session) == nil {
            try await istemci.auth.signInAnonymously()
        }
    }

    static func islem(_ islem: Islem) async throws -> OyunDurumu {
        try await cagir(Govde(islem: islem.rawValue))
    }

    /// Yakıt alır: tutar kadar ya da depoyu doldurur.
    static func yakitAl(tutarKurus: Int?, doldur: Bool) async throws -> OyunDurumu {
        try await cagir(Govde(islem: Islem.yakitAl.rawValue, tutarKurus: tutarKurus, doldur: doldur ? true : nil))
    }

    // MARK: Rent a car

    /// Oyuncuya en yakın şubeler (kiralama uygulaması).
    static func subeler() async throws -> [SubeOzeti] {
        let liste: SubeListesi = try await cagir(Govde(islem: Islem.subeler.rawValue))
        return liste.subeler
    }

    /// Şubenin bugünkü arabaları; oyuncu şubedeyse şube fiyatıyla.
    static func subeIlanlari(_ subeId: Int) async throws -> SubeIlanlari {
        try await cagir(Govde(islem: Islem.subeIlanlari.rawValue, subeId: subeId))
    }

    static func kirala(subeId: Int, ilanNo: Int, gun: Int, yerinde: Bool) async throws -> OyunDurumu {
        try await cagir(Govde(islem: Islem.kirala.rawValue, subeId: subeId, ilanNo: ilanNo, gun: gun, yerinde: yerinde))
    }

    static func uzat(gun: Int) async throws -> OyunDurumu {
        try await cagir(Govde(islem: Islem.uzat.rawValue, gun: gun))
    }

    static func subeyeGit(_ subeId: Int) async throws -> OyunDurumu {
        try await cagir(Govde(islem: Islem.subeyeGit.rawValue, subeId: subeId))
    }

    private struct Govde: Encodable {
        let islem: String
        var tutarKurus: Int?
        var doldur: Bool?
        var subeId: Int?
        var ilanNo: Int?
        var gun: Int?
        var yerinde: Bool?

        enum CodingKeys: String, CodingKey {
            case islem, doldur, gun, yerinde
            case tutarKurus = "tutar_kurus"
            case subeId = "sube_id"
            case ilanNo = "ilan_no"
        }
    }

    static func trafik() async throws -> TrafikVerisi {
        try await cagir(Govde(islem: Islem.trafik.rawValue))
    }

    private struct HataYaniti: Decodable { let hata: String }

    private static func cagir<T: Decodable>(_ govde: Govde) async throws -> T {
        do {
            return try await istemci.functions.invoke(
                "oyun",
                options: FunctionInvokeOptions(body: govde),
                decoder: JSONDecoder.oyun)
        } catch let FunctionsError.httpError(_, veri) {
            let mesaj = (try? JSONDecoder().decode(HataYaniti.self, from: veri))?.hata ?? "Sunucuya ulaşılamadı."
            throw Hata(mesaj: mesaj)
        }
    }
}
