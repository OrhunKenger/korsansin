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
        case durum, kabul, ret, trafik
        case yakitAl = "yakit_al"
        case yolcuyuAl = "yolcuyu_al"
        case parayiAl = "parayi_al"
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

    private struct Govde: Encodable {
        let islem: String
        var tutarKurus: Int?
        var doldur: Bool?

        enum CodingKeys: String, CodingKey {
            case islem, doldur
            case tutarKurus = "tutar_kurus"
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
