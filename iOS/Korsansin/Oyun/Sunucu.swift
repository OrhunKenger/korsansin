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
        case parayiAl = "parayi_al"
        case subeIlanlari = "sube_ilanlari"
        case subeyeGit = "subeye_git"
        case gidisiBirak = "gidisi_birak"
        case arabayaGec = "arabaya_gec"
        case isArayanlar = "is_arayanlar"
        case ilanVer = "ilan_ver"
        case ilanlarim
        case iseAl = "ise_al"
        case soforAta = "sofor_ata"
        case istenCikar = "isten_cikar"
        case zamCevap = "zam_cevap"
        case soforlerim, sirketim
        case yakitDoldur = "yakit_doldur"
        case sag
        case sagBasvur = "sag_basvur"
        case sagPaketAl = "sag_paket_al"
        case sagMusait = "sag_musait"
        case raporGoruldu = "rapor_goruldu"
        case onur
        case bildirimGoruldu = "bildirim_goruldu"
        case internetAra = "internet_ara"
        case durak, mesajlar
        case mesajDizisi = "mesaj_dizisi"
        case durakEylem = "durak_eylem"
        case cevirmeKarar = "cevirme_karar"
        case cevirmeCevap = "cevirme_cevap"
        case hizlandir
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

    /// kullanim: "ben" (oyuncu yeni arabaya geçer, eskisi boşta kalır) ya da "bos" (yeni araba boşta bekler).
    static func kirala(subeId: Int, ilanNo: Int, gun: Int, yerinde: Bool, kullanim: String) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.kirala.rawValue, subeId: subeId, ilanNo: ilanNo, gun: gun, yerinde: yerinde)
        g.kullanim = kullanim
        return try await cagir(g)
    }

    /// kiralamaId yoksa oyuncunun sürdüğü araba.
    static func uzat(gun: Int, kiralamaId: String? = nil) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.uzat.rawValue, gun: gun)
        g.kiralamaId = kiralamaId
        return try await cagir(g)
    }

    static func arabayaGec(_ kiralamaId: String) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.arabayaGec.rawValue)
        g.kiralamaId = kiralamaId
        return try await cagir(g)
    }

    // MARK: Şoförler

    static func isArayanlar() async throws -> AdayListesi {
        try await cagir(Govde(islem: Islem.isArayanlar.rawValue))
    }

    static func ilanlarim() async throws -> IlanListesi {
        try await cagir(Govde(islem: Islem.ilanlarim.rawValue))
    }

    static func ilanVer(isTuru: String, maasKurus: Int) async throws -> IlanListesi {
        var g = Govde(islem: Islem.ilanVer.rawValue)
        g.isTuru = isTuru
        g.maasKurus = maasKurus
        return try await cagir(g)
    }

    static func sirketim() async throws -> SirketimVerisi {
        try await cagir(Govde(islem: Islem.sirketim.rawValue))
    }

    /// Seçilen arabaların depolarını verilen sırayla doldurur.
    static func yakitDoldur(_ kiralamaIdler: [String]) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.yakitDoldur.rawValue)
        g.kiralamaIdler = kiralamaIdler
        return try await cagir(g)
    }

    // MARK: ŞAG

    static func sagBasvur(adSoyad: String, kiralamaId: String) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.sagBasvur.rawValue)
        g.adSoyad = adSoyad
        g.kiralamaId = kiralamaId
        return try await cagir(g)
    }

    static func sagPaketAl(_ paket: String) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.sagPaketAl.rawValue)
        g.paket = paket
        return try await cagir(g)
    }

    static func sagMusait(_ acik: Bool) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.sagMusait.rawValue)
        g.acik = acik
        return try await cagir(g)
    }

    static func soforlerim() async throws -> SoforListesi {
        try await cagir(Govde(islem: Islem.soforlerim.rawValue))
    }

    /// Adayı işe alır; kiralamaId verilirse o boştaki arabaya koyar.
    static func iseAl(anahtar: String, kiralamaId: String?) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.iseAl.rawValue)
        g.anahtar = anahtar
        g.kiralamaId = kiralamaId
        return try await cagir(g)
    }

    /// Şoförü boştaki arabaya koyar; kiralamaId nil ise arabadan alır.
    static func soforAta(soforId: String, kiralamaId: String?) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.soforAta.rawValue)
        g.soforId = soforId
        g.kiralamaId = kiralamaId
        return try await cagir(g)
    }

    static func istenCikar(_ soforId: String) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.istenCikar.rawValue)
        g.soforId = soforId
        return try await cagir(g)
    }

    static func zamCevap(soforId: String, kabul: Bool) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.zamCevap.rawValue)
        g.soforId = soforId
        g.kabul = kabul
        return try await cagir(g)
    }

    // MARK: Onur, durak, çevirme

    /// dolas: durağın haber verdiği çevirmeyi dolaşan yoldan git.
    static func kabul(dolas: Bool) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.kabul.rawValue)
        g.dolas = dolas ? true : nil
        return try await cagir(g)
    }

    static func onur() async throws -> OnurSayfasi {
        try await cagir(Govde(islem: Islem.onur.rawValue))
    }

    static func bildirimGoruldu(_ idler: [Int]) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.bildirimGoruldu.rawValue)
        g.idler = idler
        return try await cagir(g)
    }

    static func internetAra(_ sorgu: String) async throws -> AramaSonucu {
        var g = Govde(islem: Islem.internetAra.rawValue)
        g.sorgu = sorgu
        return try await cagir(g)
    }

    static func durak(_ id: Int) async throws -> DurakSayfasi {
        var g = Govde(islem: Islem.durak.rawValue)
        g.durakId = id
        return try await cagir(g)
    }

    static func mesajlar() async throws -> SohbetListesi {
        try await cagir(Govde(islem: Islem.mesajlar.rawValue))
    }

    static func mesajDizisi(_ durakId: Int) async throws -> SohbetDizisi {
        var g = Govde(islem: Islem.mesajDizisi.rawValue)
        g.durakId = durakId
        return try await cagir(g)
    }

    /// Hazır cevap: sartlar | katil | uzat | ayril (katıl ve uzatta periyot).
    static func durakEylem(durakId: Int, eylem: String, periyot: String?) async throws -> SohbetDizisi {
        var g = Govde(islem: Islem.durakEylem.rawValue)
        g.durakId = durakId
        g.eylem = eylem
        g.periyot = periyot
        return try await cagir(g)
    }

    /// Polis durdurunca: akraba | rusvet (tutarla) | kac | dogru.
    static func cevirmeKarar(secim: String, tutarKurus: Int?) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.cevirmeKarar.rawValue, tutarKurus: tutarKurus)
        g.secim = secim
        return try await cagir(g)
    }

    /// Çapraz sorgunun cevapları (seçeneklerin sırası).
    static func cevirmeCevap(_ cevaplar: [Int]) async throws -> OyunDurumu {
        var g = Govde(islem: Islem.cevirmeCevap.rawValue)
        g.cevaplar = cevaplar
        return try await cagir(g)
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
        var kullanim: String?
        var kiralamaId: String?
        var anahtar: String?
        var soforId: String?
        var kabul: Bool?
        var isTuru: String?
        var maasKurus: Int?
        var kiralamaIdler: [String]?
        var adSoyad: String?
        var paket: String?
        var acik: Bool?
        var dolas: Bool?
        var idler: [Int]?
        var sorgu: String?
        var durakId: Int?
        var eylem: String?
        var periyot: String?
        var secim: String?
        var cevaplar: [Int]?

        enum CodingKeys: String, CodingKey {
            case islem, doldur, gun, yerinde, kullanim, anahtar, kabul, paket, acik
            case dolas, idler, sorgu, eylem, periyot, secim, cevaplar
            case durakId = "durak_id"
            case adSoyad = "ad_soyad"
            case tutarKurus = "tutar_kurus"
            case subeId = "sube_id"
            case ilanNo = "ilan_no"
            case kiralamaId = "kiralama_id"
            case soforId = "sofor_id"
            case isTuru = "is_turu"
            case maasKurus = "maas_kurus"
            case kiralamaIdler = "kiralama_idler"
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
