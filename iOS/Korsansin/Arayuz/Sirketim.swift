import SwiftUI

// Şirketim uygulaması: bütün arabalar (plaka, model, kalan süre, kazanç), şoförler gün gün,
// oyuncunun kendi yolculukları. Veri tek istekle gelir (sunucu: "sirketim").

// MARK: - Veri

struct SirketimVerisi: Decodable, Equatable {
    let gun: Int
    let gunSayisi: Int
    let yakitFiyatlari: [String: Int]
    let arabalar: [SirketAraci]
    let soforler: [SirketSoforu]
    let yolculuklar: [BenimYolculugum]
}

struct SirketAraci: Decodable, Equatable, Identifiable, Hashable {
    let id: String
    let plaka: String
    let model: ModelOzeti
    let yil: Int
    let km: Int
    let renk: String
    let sahiplik: String  // kiralik (ileride satın alınan)
    let tur: String  // sabit | pay
    let gunlukKurus: Int
    let payOrani: Double
    let gun: Int
    let odenenKurus: Int
    let baslangic: Date
    let bitis: Date
    let durum: String  // aktif | bitti ...
    let kullanan: String  // oyuncu | sofor | bos
    let sofor: Kisi?
    let yakitL: Double
    let sube: SubeOzeti?
    let toplam: Toplam
    let gunler: [AracGunu]

    struct Kisi: Decodable, Equatable, Hashable {
        let id: String
        let ad: String
    }

    struct Toplam: Decodable, Equatable, Hashable {
        let yolculuk: Int
        let kazanc: Int
    }

    var aktif: Bool { durum == "aktif" }
    var renkAdi: String {
        ["beyaz": "Beyaz", "gri": "Gri", "siyah": "Siyah", "gumus": "Gümüş",
         "lacivert": "Lacivert", "kirmizi": "Kırmızı"][renk] ?? "Beyaz"
    }
    var kullananAdi: String {
        if !aktif { return "Bitti" }
        switch kullanan {
        case "oyuncu": return "Ben"
        case "sofor": return sofor?.ad ?? "Şoför"
        default: return "Boşta"
        }
    }
    var kullananSimgesi: String {
        if !aktif { return "flag.checkered" }
        switch kullanan {
        case "oyuncu": return "steeringwheel"
        case "sofor": return "person.fill"
        default: return "parkingsign"
        }
    }
}

struct AracGunu: Decodable, Equatable, Hashable, Identifiable {
    let gun: Int
    let yolculuk: Int
    let gelir: Int
    let masraf: Int
    let kazanc: Int
    var id: Int { gun }
}

struct SirketSoforu: Decodable, Equatable, Identifiable, Hashable {
    let id: String
    let ad: String
    let yas: Int
    let yuz: String?
    let deneyim: Int
    let isTuru: String
    let maasKurus: Int
    let ozellikler: [String]
    let durum: String
    let kiralamaId: String?
    let plaka: String?
    let zamIstegiKurus: Int?
    let defter: [Gun]

    struct Gun: Decodable, Equatable, Hashable, Identifiable {
        let gun: Int
        let yolculuk: Int
        let gelir: Int
        let masraf: Int
        let maas: Int
        let oyuncuPayi: Int
        let soforPayi: Int
        let kapandi: Bool
        var id: Int { gun }
    }

    var maasli: Bool { isTuru == "maas" }
    var bizeKalan: Int { defter.reduce(0) { $0 + $1.oyuncuPayi } }
    var yolculukSayisi: Int { defter.reduce(0) { $0 + $1.yolculuk } }
    var durumAdi: String {
        ["calisiyor": "Çalışıyor", "bekliyor": "Araba bekliyor", "ayrildi": "Ayrıldı"][durum] ?? durum
    }
    var durumRengi: Color {
        switch durum {
        case "calisiyor": return Renkler.para
        case "bekliyor": return Renkler.ana
        default: return .secondary
        }
    }
}

struct BenimYolculugum: Decodable, Equatable, Identifiable, Hashable {
    let id: String
    let kiralamaId: String?
    let plaka: String?
    let yolcuAdi: String
    let alis: Yer
    let varis: Yer
    let ucretKurus: Int
    let firmaPayiKurus: Int
    let kazancKurus: Int
    let mesafeM: Double
    let sureDk: Double
    let odemeAn: Date
    let gun: Int
    let saat: String
}

extension Yer: Hashable {
    func hash(into h: inout Hasher) {
        h.combine(ad)
        h.combine(enlem)
        h.combine(boylam)
    }
}

// MARK: - Uygulama

struct SirketimUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var sekme = 0
    @State private var veri: SirketimVerisi?
    @State private var hata: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $sekme) {
                    Text("Arabalar").tag(0)
                    Text("Şoförler").tag(1)
                    Text("Yolculuklar").tag(2)
                    Text("Yakıt").tag(3)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12 * k)
                .padding(.bottom, 6 * k)

                Group {
                    if let veri {
                        switch sekme {
                        case 0: ArabalarSekmesi(veri: veri, oyun: oyun, k: k)
                        case 1: SoforlerSekmesi(veri: veri, oyun: oyun, k: k)
                        case 2: YolculuklarimSekmesi(veri: veri, oyun: oyun, k: k)
                        default: YakitSekmesi(veri: veri, oyun: oyun, k: k) { await yukle() }
                        }
                    } else if let hata {
                        Text(hata).font(.system(size: 13 * k)).foregroundStyle(.secondary)
                            .frame(maxHeight: .infinity)
                    } else {
                        ProgressView().tint(.white).frame(maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .refreshable { await yukle() }
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: sekme)
            }
            .background(Color.black)
            .navigationTitle("Şirketim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
            .navigationDestination(for: SirketAraci.self) { a in
                AracDetayi(arac: a, veri: veri, oyun: oyun, k: k)
            }
            .navigationDestination(for: SirketSoforu.self) { s in
                // Yönetim işleminden sonra veri tazelenir; sayfa güncel şoförü gösterir.
                SoforDetayi(sofor: veri?.soforler.first { $0.id == s.id } ?? s, oyun: oyun, k: k) { await yukle() }
            }
        }
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.selection, trigger: sekme)
        // Oyun saatinde her saat başı tazelenir (kazançlar, kalan süreler).
        .task(id: (oyun.durum?.zaman.toplamDakika ?? 0) / 60) { await yukle() }
    }

    private func yukle() async {
        do {
            let v = try await Sunucu.sirketim()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                veri = v
                hata = nil
            }
        } catch {
            if veri == nil { hata = error.localizedDescription }
        }
    }
}

// MARK: - Ortak parçalar

/// Türk plakası: solda mavi TR şeridi, beyaz zemin, siyah yazı.
struct PlakaGorunumu: View {
    let plaka: String
    var boy: CGFloat = 1

    var body: some View {
        HStack(spacing: 0) {
            Text("TR")
                .font(.system(size: 7.5 * boy, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 13 * boy)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 2 * boy)
                .background(Color(red: 0.0, green: 0.22, blue: 0.62))
            Text(plaka)
                .font(.system(size: 14 * boy, weight: .heavy, design: .monospaced))
                .foregroundStyle(.black)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6 * boy)
        }
        .frame(height: 24 * boy)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 3.5 * boy, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 3.5 * boy, style: .continuous)
            .stroke(Color.black.opacity(0.85), lineWidth: 1.2 * boy))
    }
}

struct FiltreSecenegi<T: Hashable>: Identifiable {
    let deger: T
    let ad: String
    var id: T { deger }
}

/// Açılır filtre çipi: varsayılandan farklıysa sarı yanar.
struct FiltreCipi<T: Hashable>: View {
    let baslik: String
    let secenekler: [FiltreSecenegi<T>]
    @Binding var secim: T
    let varsayilan: T
    let k: CGFloat

    var body: some View {
        let acik = secim != varsayilan
        Menu {
            Picker(baslik, selection: $secim) {
                ForEach(secenekler) { Text($0.ad).tag($0.deger) }
            }
        } label: {
            HStack(spacing: 4 * k) {
                Text(acik ? (secenekler.first(where: { $0.deger == secim })?.ad ?? baslik) : baslik)
                Image(systemName: "chevron.down").font(.system(size: 9 * k, weight: .bold))
            }
            .font(.system(size: 12.5 * k, weight: .bold))
            .foregroundStyle(acik ? Color.black : Color.white)
            .padding(.horizontal, 11 * k)
            .padding(.vertical, 7 * k)
            .background(Capsule().fill(acik ? AnyShapeStyle(Renkler.ana) : AnyShapeStyle(Color.white.opacity(0.1))))
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: acik)
        }
        .sensoryFeedback(.selection, trigger: secim)
    }
}

/// Kuruş tutarı: artı yeşil, eksi kırmızı.
struct KazancMetni: View {
    let kurus: Int
    var boyut: CGFloat = 15

    var body: some View {
        Text((kurus < 0 ? "−" : "") + Bicim.para(abs(kurus)))
            .font(.system(size: boyut, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(kurus < 0 ? Renkler.varis : (kurus == 0 ? Color.secondary : Renkler.para))
            .contentTransition(.numericText(value: Double(kurus)))
    }
}

/// Kartların ortak zemini.
private struct SirketKarti: ViewModifier {
    let k: CGFloat
    func body(content: Content) -> some View {
        content
            .padding(14 * k)
            .background(RoundedRectangle(cornerRadius: 20 * k, style: .continuous).fill(Color(white: 0.09)))
            .overlay(RoundedRectangle(cornerRadius: 20 * k, style: .continuous)
                .stroke(LinearGradient(colors: [Renkler.ana.opacity(0.3), .white.opacity(0.04)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

private extension View {
    func sirketKarti(_ k: CGFloat) -> some View { modifier(SirketKarti(k: k)) }

    /// Listede sırayla yaylanarak belirme.
    func siraylaBelir(_ sira: Int) -> some View {
        modifier(SiraylaBelir(sira: sira))
    }
}

private struct SiraylaBelir: ViewModifier {
    let sira: Int
    @State private var goster = false
    func body(content: Content) -> some View {
        content
            .opacity(goster ? 1 : 0)
            .offset(y: goster ? 0 : 18)
            .scaleEffect(goster ? 1 : 0.96)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.82).delay(Double(min(sira, 10)) * 0.04)) {
                    goster = true
                }
            }
    }
}

/// Gün gün kazanç çubukları (en yeni sağda); çubuklar açılışta büyür.
struct KazancGrafigi: View {
    let degerler: [(gun: Int, kurus: Int)]
    let k: CGFloat
    @State private var buyu = false

    var body: some View {
        let enBuyuk = max(1, degerler.map { abs($0.kurus) }.max() ?? 1)
        HStack(alignment: .bottom, spacing: 3 * k) {
            ForEach(Array(degerler.enumerated()), id: \.element.gun) { i, d in
                let oran = CGFloat(abs(d.kurus)) / CGFloat(enBuyuk)
                RoundedRectangle(cornerRadius: 3 * k, style: .continuous)
                    .fill(d.kurus < 0 ? Renkler.varis.gradient : Renkler.para.gradient)
                    .frame(height: max(3 * k, 70 * k * oran * (buyu ? 1 : 0)))
                    .frame(maxWidth: .infinity)
                    .animation(.spring(response: 0.6, dampingFraction: 0.75).delay(Double(i) * 0.02), value: buyu)
            }
        }
        .frame(height: 70 * k, alignment: .bottom)
        .onAppear { buyu = true }
    }
}

@MainActor
private func kalanDakika(_ bitis: Date, _ oyun: OyunDeposu) -> Double {
    max(0, bitis.timeIntervalSince(oyun.sunucuSimdi)) * (oyun.durum?.zaman.hiz ?? 60) / 60
}

// MARK: - Arabalar

private enum AracDurumu: String { case aktif, biten, hepsi }
private enum Siralama: String { case bitis, kazanc, model, plaka }

struct ArabalarSekmesi: View {
    let veri: SirketimVerisi
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var arama = ""
    @State private var durum = AracDurumu.aktif
    @State private var kullanan = "hepsi"
    @State private var model = 0
    @State private var tur = "hepsi"
    @State private var siralama = Siralama.bitis

    private var liste: [SirketAraci] {
        var l = veri.arabalar.filter { a in
            switch durum {
            case .aktif: if !a.aktif { return false }
            case .biten: if a.aktif { return false }
            case .hepsi: break
            }
            if kullanan != "hepsi" && (!a.aktif || a.kullanan != kullanan) { return false }
            if model != 0 && a.model.id != model { return false }
            if tur != "hepsi" && a.tur != tur { return false }
            let q = arama.trimmingCharacters(in: .whitespaces).lowercased(with: Locale(identifier: "tr_TR"))
            if !q.isEmpty {
                let metin = "\(a.plaka) \(a.model.ad) \(a.sofor?.ad ?? "")".lowercased(with: Locale(identifier: "tr_TR"))
                let sade = metin.replacingOccurrences(of: " ", with: "")
                if !metin.contains(q) && !sade.contains(q.replacingOccurrences(of: " ", with: "")) { return false }
            }
            return true
        }
        switch siralama {
        case .bitis: l.sort { $0.bitis < $1.bitis }
        case .kazanc: l.sort { $0.toplam.kazanc > $1.toplam.kazanc }
        case .model: l.sort { $0.model.ad < $1.model.ad }
        case .plaka: l.sort { $0.plaka < $1.plaka }
        }
        return l
    }

    var body: some View {
        let l = liste
        let modeller = Dictionary(veri.arabalar.map { ($0.model.id, $0.model.ad) }, uniquingKeysWith: { a, _ in a })
            .sorted { $0.value < $1.value }

        ScrollView {
            LazyVStack(spacing: 12 * k, pinnedViews: []) {
                Ozet(arabalar: veri.arabalar, gunSayisi: veri.gunSayisi, k: k)

                HStack(spacing: 8 * k) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Plaka, model, şoför", text: $arama)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    if !arama.isEmpty {
                        Button { arama = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    }
                }
                .font(.system(size: 14 * k))
                .padding(.horizontal, 12 * k)
                .frame(height: 38 * k)
                .background(Capsule().fill(Color.white.opacity(0.08)))

                ScrollView(.horizontal) {
                    HStack(spacing: 6 * k) {
                        FiltreCipi(baslik: "Durum", secenekler: [
                            .init(deger: AracDurumu.aktif, ad: "Aktif"),
                            .init(deger: .biten, ad: "Süresi biten"),
                            .init(deger: .hepsi, ad: "Hepsi"),
                        ], secim: $durum, varsayilan: .aktif, k: k)
                        FiltreCipi(baslik: "Kullanan", secenekler: [
                            .init(deger: "hepsi", ad: "Hepsi"),
                            .init(deger: "oyuncu", ad: "Ben"),
                            .init(deger: "sofor", ad: "Şoför"),
                            .init(deger: "bos", ad: "Boşta"),
                        ], secim: $kullanan, varsayilan: "hepsi", k: k)
                        FiltreCipi(baslik: "Model",
                                   secenekler: [FiltreSecenegi(deger: 0, ad: "Hepsi")] + modeller.map { FiltreSecenegi(deger: $0.key, ad: $0.value) },
                                   secim: $model, varsayilan: 0, k: k)
                        FiltreCipi(baslik: "Kiralama", secenekler: [
                            .init(deger: "hepsi", ad: "Hepsi"),
                            .init(deger: "sabit", ad: "Günlük ücretli"),
                            .init(deger: "pay", ad: "Kazançtan pay"),
                        ], secim: $tur, varsayilan: "hepsi", k: k)
                        FiltreCipi(baslik: "Sırala", secenekler: [
                            .init(deger: Siralama.bitis, ad: "Önce bitecek"),
                            .init(deger: .kazanc, ad: "En çok kazandıran"),
                            .init(deger: .model, ad: "Model"),
                            .init(deger: .plaka, ad: "Plaka"),
                        ], secim: $siralama, varsayilan: .bitis, k: k)
                    }
                }
                .scrollIndicators(.hidden)

                if l.isEmpty {
                    Text("Araba yok")
                        .font(.system(size: 14 * k, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 30 * k)
                }
                ForEach(Array(l.enumerated()), id: \.element.id) { i, a in
                    NavigationLink(value: a) {
                        AracKarti(arac: a, oyun: oyun, k: k)
                    }
                    .buttonStyle(BasmaStili())
                    .siraylaBelir(i)
                }
            }
            .padding(12 * k)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: l.map(\.id))
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    /// Üstte: aktif araba sayısı, kimde kaç tane, son günlerin toplam kazancı.
    private struct Ozet: View {
        let arabalar: [SirketAraci]
        let gunSayisi: Int
        let k: CGFloat

        var body: some View {
            let aktif = arabalar.filter(\.aktif)
            let kazanc = arabalar.reduce(0) { $0 + $1.toplam.kazanc }
            VStack(alignment: .leading, spacing: 10 * k) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(aktif.count)")
                        .font(.system(size: 34 * k, weight: .black, design: .rounded))
                        .contentTransition(.numericText(value: Double(aktif.count)))
                    Text("araba").font(.system(size: 15 * k, weight: .bold)).foregroundStyle(.secondary)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        KazancMetni(kurus: kazanc, boyut: 20 * k)
                        Text("Son \(gunSayisi) gün").font(.system(size: 11 * k, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 6 * k) {
                    Cip(metin: "Ben \(aktif.filter { $0.kullanan == "oyuncu" }.count)", simge: "steeringwheel", s: k)
                    Cip(metin: "Şoför \(aktif.filter { $0.kullanan == "sofor" }.count)", simge: "person.fill", s: k)
                    Cip(metin: "Boşta \(aktif.filter { $0.kullanan == "bos" }.count)", simge: "parkingsign", s: k)
                }
            }
            .sirketKarti(k)
        }
    }
}

struct AracKarti: View {
    let arac: SirketAraci
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * k) {
            HStack(alignment: .center, spacing: 10 * k) {
                PlakaGorunumu(plaka: arac.plaka, boy: k)
                Spacer(minLength: 0)
                Label(arac.kullananAdi, systemImage: arac.kullananSimgesi)
                    .font(.system(size: 12 * k, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(arac.aktif && arac.kullanan == "oyuncu" ? Color.black : Color.white)
                    .padding(.horizontal, 9 * k)
                    .padding(.vertical, 5 * k)
                    .background(Capsule().fill(arac.aktif && arac.kullanan == "oyuncu"
                        ? AnyShapeStyle(Renkler.ana) : AnyShapeStyle(Color.white.opacity(0.12))))
            }

            VStack(alignment: .leading, spacing: 2 * k) {
                Text(arac.model.ad)
                    .font(.system(size: 17 * k, weight: .black, design: .rounded))
                    .lineLimit(1)
                Text("\(String(arac.yil)) · \(arac.renkAdi) · \(arac.model.yakitAdi)")
                    .font(.system(size: 12 * k, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            KalanSure(arac: arac, oyun: oyun, k: k)

            HStack {
                Label("\(arac.toplam.yolculuk) yolculuk", systemImage: "person.2.fill")
                    .font(.system(size: 12 * k, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                KazancMetni(kurus: arac.toplam.kazanc, boyut: 16 * k)
            }
        }
        .foregroundStyle(.primary)
        .sirketKarti(k)
        .opacity(arac.aktif ? 1 : 0.6)
    }
}

/// Kiralamanın bitişine kalan süre ve dolan çubuk; canlı akar.
struct KalanSure: View {
    let arac: SirketAraci
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let toplam = max(1, arac.bitis.timeIntervalSince(arac.baslangic))
            let gecen = min(1, max(0, oyun.sunucuSimdi.timeIntervalSince(arac.baslangic) / toplam))
            let kalan = kalanDakika(arac.bitis, oyun)
            let az = arac.aktif && kalan < 24 * 60
            VStack(spacing: 5 * k) {
                HStack {
                    Text(arac.aktif ? "\(Bicim.sure(kalan)) kaldı" : "Süresi bitti")
                        .contentTransition(.numericText())
                    Spacer()
                    Text("Bitiş \(oyun.gunTarihi(oyunGunu(arac.bitis))) \(oyun.saat(oyun.oyunDakikasi(arac.bitis)).saat)")
                }
                .font(.system(size: 11.5 * k, weight: .semibold).monospacedDigit())
                .foregroundStyle(az ? Renkler.varis : Color.secondary)
                IlerlemeCubugu(oran: arac.aktif ? gecen : 1, renk: az ? Renkler.varis : Renkler.ana)
            }
        }
    }

    private func oyunGunu(_ an: Date) -> Int { Int(oyun.oyunDakikasi(an) / 1440) + 1 }
}

// MARK: - Araba detayı

struct AracDetayi: View {
    let arac: SirketAraci
    let veri: SirketimVerisi?
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat

    var body: some View {
        let yolculuklar = (veri?.yolculuklar ?? []).filter { $0.kiralamaId == arac.id }
        ScrollView {
            VStack(spacing: 14 * k) {
                VStack(spacing: 10 * k) {
                    PlakaGorunumu(plaka: arac.plaka, boy: 1.6 * k)
                        .siraylaBelir(0)
                    Text(arac.model.ad)
                        .font(.system(size: 22 * k, weight: .black, design: .rounded))
                    Label(arac.kullananAdi, systemImage: arac.kullananSimgesi)
                        .font(.system(size: 13 * k, weight: .bold))
                        .foregroundStyle(.secondary)
                    KalanSure(arac: arac, oyun: oyun, k: k)
                }
                .sirketKarti(k)

                VStack(alignment: .leading, spacing: 12 * k) {
                    HStack {
                        Text("Kazanç").font(.system(size: 15 * k, weight: .heavy))
                        Spacer()
                        KazancMetni(kurus: arac.toplam.kazanc, boyut: 18 * k)
                    }
                    if !arac.gunler.isEmpty {
                        KazancGrafigi(degerler: arac.gunler.reversed().map { (gun: $0.gun, kurus: $0.kazanc) }, k: k)
                    }
                    ForEach(arac.gunler) { g in
                        HStack {
                            Text(oyun.gunTarihi(g.gun)).font(.system(size: 13 * k, weight: .bold))
                            Text("\(g.yolculuk) yolculuk").font(.system(size: 11.5 * k)).foregroundStyle(.secondary)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1 * k) {
                                KazancMetni(kurus: g.kazanc, boyut: 14 * k)
                                Text("Gelir \(Bicim.para(g.gelir)) · Masraf \(Bicim.para(g.masraf))")
                                    .font(.system(size: 10.5 * k)).foregroundStyle(.secondary)
                            }
                        }
                        Divider().opacity(0.3)
                    }
                }
                .sirketKarti(k)

                VStack(spacing: 0) {
                    Satir(ad: "Model yılı", deger: String(arac.yil), k: k)
                    Satir(ad: "Kilometre", deger: Bicim.kmSayisi(arac.km), k: k)
                    Satir(ad: "Renk", deger: arac.renkAdi, k: k)
                    Satir(ad: "Yakıt", deger: "\(arac.model.yakitAdi) · \(Bicim.litre(arac.yakitL)) / \(Bicim.litre(arac.model.depo))", k: k)
                    Satir(ad: "Sahiplik", deger: arac.sahiplik == "kiralik" ? "Kiralık" : "Satın alındı", k: k)
                    Satir(ad: "Kiralama", deger: arac.tur == "pay"
                          ? "Kazancın %\(Int((arac.payOrani * 100).rounded())) firmaya"
                          : "\(Bicim.para(arac.gunlukKurus)) / gün", k: k)
                    Satir(ad: "Ödenen kira", deger: Bicim.para(arac.odenenKurus), k: k)
                    if let s = arac.sube {
                        Satir(ad: "Firma", deger: "\(s.firma.ad) · \(s.ilce)", k: k)
                    }
                    Satir(ad: "Başlangıç", deger: tarih(arac.baslangic), k: k)
                    Satir(ad: "Bitiş", deger: tarih(arac.bitis), k: k, son: true)
                }
                .sirketKarti(k)

                if !yolculuklar.isEmpty {
                    VStack(alignment: .leading, spacing: 8 * k) {
                        Text("Benim yolculuklarım").font(.system(size: 15 * k, weight: .heavy))
                        ForEach(yolculuklar) { y in YolculukSatiri(y: y, oyun: oyun, k: k, plakaGoster: false) }
                    }
                    .sirketKarti(k)
                }
            }
            .padding(12 * k)
        }
        .scrollIndicators(.hidden)
        .background(Color.black)
        .navigationTitle(arac.plaka)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tarih(_ an: Date) -> String {
        let d = oyun.oyunDakikasi(an)
        return "\(oyun.gunTarihi(Int(d / 1440) + 1)) \(oyun.saat(d).saat)"
    }

    private struct Satir: View {
        let ad: String
        let deger: String
        let k: CGFloat
        var son = false
        var body: some View {
            VStack(spacing: 0) {
                HStack {
                    Text(ad).foregroundStyle(.secondary)
                    Spacer()
                    Text(deger).fontWeight(.semibold).multilineTextAlignment(.trailing)
                }
                .font(.system(size: 13 * k))
                .padding(.vertical, 8 * k)
                if !son { Divider().opacity(0.3) }
            }
        }
    }
}

// MARK: - Şoförler

struct SoforlerSekmesi: View {
    let veri: SirketimVerisi
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var durum = "calisan"
    @State private var tur = "hepsi"
    @State private var siralama = "kazanc"

    var body: some View {
        var l = veri.soforler.filter { s in
            switch durum {
            case "calisan": if s.durum == "ayrildi" { return false }
            case "ayrilan": if s.durum != "ayrildi" { return false }
            default: break
            }
            return tur == "hepsi" || s.isTuru == tur
        }
        if siralama == "kazanc" { l.sort { $0.bizeKalan > $1.bizeKalan } } else { l.sort { $0.ad < $1.ad } }

        return ScrollView {
            LazyVStack(spacing: 12 * k) {
                ScrollView(.horizontal) {
                    HStack(spacing: 6 * k) {
                        FiltreCipi(baslik: "Durum", secenekler: [
                            .init(deger: "calisan", ad: "Çalışanlar"),
                            .init(deger: "ayrilan", ad: "Ayrılanlar"),
                            .init(deger: "hepsi", ad: "Hepsi"),
                        ], secim: $durum, varsayilan: "calisan", k: k)
                        FiltreCipi(baslik: "Çalışma", secenekler: [
                            .init(deger: "hepsi", ad: "Hepsi"),
                            .init(deger: "maas", ad: "Maaşlı"),
                            .init(deger: "ortak", ad: "Ortak"),
                        ], secim: $tur, varsayilan: "hepsi", k: k)
                        FiltreCipi(baslik: "Sırala", secenekler: [
                            .init(deger: "kazanc", ad: "En çok kazandıran"),
                            .init(deger: "ad", ad: "Ada göre"),
                        ], secim: $siralama, varsayilan: "kazanc", k: k)
                    }
                }
                .scrollIndicators(.hidden)

                if l.isEmpty {
                    Text("Şoför yok")
                        .font(.system(size: 14 * k, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 30 * k)
                }
                ForEach(Array(l.enumerated()), id: \.element.id) { i, s in
                    NavigationLink(value: s) {
                        HStack(spacing: 12 * k) {
                            YuzResmi(adres: s.yuz, ad: s.ad, boyut: 52 * k)
                            VStack(alignment: .leading, spacing: 3 * k) {
                                HStack(spacing: 6 * k) {
                                    Text(s.ad).font(.system(size: 16 * k, weight: .black, design: .rounded)).lineLimit(1)
                                    if s.zamIstegiKurus != nil && s.durum != "ayrildi" {
                                        Label("Zam", systemImage: "arrow.up.circle.fill")
                                            .font(.system(size: 10.5 * k, weight: .heavy))
                                            .foregroundStyle(.orange)
                                            .padding(.horizontal, 6 * k).padding(.vertical, 2 * k)
                                            .background(Capsule().fill(Color.orange.opacity(0.15)))
                                    }
                                }
                                HStack(spacing: 5 * k) {
                                    Circle().fill(s.durumRengi).frame(width: 7 * k, height: 7 * k)
                                    Text(s.durumAdi)
                                    if let p = s.plaka { Text("· \(p)").monospaced() }
                                }
                                .font(.system(size: 11.5 * k, weight: .semibold))
                                .foregroundStyle(.secondary)
                                Text(s.maasli ? "Maaşlı · \(Bicim.para(s.maasKurus))/gün" : "Ortak")
                                    .font(.system(size: 11.5 * k, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            VStack(alignment: .trailing, spacing: 2 * k) {
                                KazancMetni(kurus: s.bizeKalan, boyut: 16 * k)
                                Text("\(s.yolculukSayisi) yolculuk")
                                    .font(.system(size: 11 * k)).foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                        .sirketKarti(k)
                    }
                    .buttonStyle(BasmaStili())
                    .siraylaBelir(i)
                }
            }
            .padding(12 * k)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: l.map(\.id))
        }
        .scrollIndicators(.hidden)
    }
}

struct SoforDetayi: View {
    let sofor: SirketSoforu
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    let degisti: () async -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 14 * k) {
                VStack(spacing: 8 * k) {
                    YuzResmi(adres: sofor.yuz, ad: sofor.ad, boyut: 88 * k).siraylaBelir(0)
                    Text(sofor.ad).font(.system(size: 22 * k, weight: .black, design: .rounded))
                    Text("\(sofor.yas) yaş · \(SoforMetni.deneyim(sofor.deneyim))")
                        .font(.system(size: 13 * k)).foregroundStyle(.secondary)
                    HStack(spacing: 6 * k) {
                        Cip(metin: sofor.durumAdi, simge: "circle.fill", s: k, renk: sofor.durumRengi)
                        Cip(metin: sofor.maasli ? "Maaşlı \(Bicim.para(sofor.maasKurus))" : "Ortak", simge: "banknote.fill", s: k)
                        if let p = sofor.plaka { Cip(metin: p, simge: "car.fill", s: k) }
                    }
                    if !sofor.ozellikler.isEmpty {
                        OzellikListesi(ozellikler: sofor.ozellikler, k: k)
                    }
                }
                .frame(maxWidth: .infinity)
                .sirketKarti(k)

                if sofor.durum != "ayrildi" {
                    SoforYonetimi(soforId: sofor.id, ad: sofor.ad, durum: sofor.durum, maasKurus: sofor.maasKurus,
                                  zamIstegiKurus: sofor.zamIstegiKurus, oyun: oyun, k: k, degisti: degisti)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .sirketKarti(k)
                        .siraylaBelir(1)
                }

                VStack(alignment: .leading, spacing: 12 * k) {
                    HStack {
                        Text("Bize kalan").font(.system(size: 15 * k, weight: .heavy))
                        Spacer()
                        KazancMetni(kurus: sofor.bizeKalan, boyut: 18 * k)
                    }
                    if !sofor.defter.isEmpty {
                        KazancGrafigi(degerler: sofor.defter.reversed().map { (gun: $0.gun, kurus: $0.oyuncuPayi) }, k: k)
                    }
                    if sofor.defter.isEmpty {
                        Text("Kayıt yok").font(.system(size: 13 * k)).foregroundStyle(.secondary)
                    }
                    ForEach(sofor.defter) { g in
                        VStack(alignment: .leading, spacing: 4 * k) {
                            HStack {
                                Text(oyun.gunTarihi(g.gun)).font(.system(size: 13 * k, weight: .bold))
                                if !g.kapandi {
                                    Text("Bugün").font(.system(size: 10 * k, weight: .heavy)).foregroundStyle(.black)
                                        .padding(.horizontal, 6 * k).padding(.vertical, 2 * k)
                                        .background(Capsule().fill(Renkler.ana))
                                }
                                Spacer()
                                KazancMetni(kurus: g.oyuncuPayi, boyut: 14 * k)
                            }
                            HStack(spacing: 10 * k) {
                                Text("\(g.yolculuk) yolculuk")
                                Text("Gelir \(Bicim.para(g.gelir))")
                                Text("Masraf \(Bicim.para(g.masraf))")
                                Text(sofor.maasli ? "Maaş \(Bicim.para(g.maas))" : "Şoföre \(Bicim.para(g.soforPayi))")
                            }
                            .font(.system(size: 10.5 * k))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        }
                        Divider().opacity(0.3)
                    }
                }
                .sirketKarti(k)
            }
            .padding(12 * k)
        }
        .scrollIndicators(.hidden)
        .background(Color.black)
        .navigationTitle(sofor.ad)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Yolculuklarım

struct YolculuklarimSekmesi: View {
    let veri: SirketimVerisi
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var plaka = "hepsi"
    @State private var siralama = "yeni"

    var body: some View {
        var l = veri.yolculuklar.filter { plaka == "hepsi" || $0.plaka == plaka }
        switch siralama {
        case "kazanc": l.sort { $0.kazancKurus > $1.kazancKurus }
        case "mesafe": l.sort { $0.mesafeM > $1.mesafeM }
        default: break  // sunucu yeniden eskiye verir
        }
        let plakalar = Array(Set(veri.yolculuklar.compactMap(\.plaka))).sorted()
        let gunler = siralama == "yeni" ? Dictionary(grouping: l, by: \.gun).sorted { $0.key > $1.key } : []

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12 * k) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(l.count)")
                        .font(.system(size: 30 * k, weight: .black, design: .rounded))
                        .contentTransition(.numericText(value: Double(l.count)))
                    Text("yolculuk").font(.system(size: 14 * k, weight: .bold)).foregroundStyle(.secondary)
                    Spacer()
                    KazancMetni(kurus: l.reduce(0) { $0 + $1.kazancKurus }, boyut: 20 * k)
                }

                ScrollView(.horizontal) {
                    HStack(spacing: 6 * k) {
                        FiltreCipi(baslik: "Araba",
                                   secenekler: [FiltreSecenegi(deger: "hepsi", ad: "Hepsi")] + plakalar.map { FiltreSecenegi(deger: $0, ad: $0) },
                                   secim: $plaka, varsayilan: "hepsi", k: k)
                        FiltreCipi(baslik: "Sırala", secenekler: [
                            .init(deger: "yeni", ad: "En yeni"),
                            .init(deger: "kazanc", ad: "En çok kazandıran"),
                            .init(deger: "mesafe", ad: "En uzun"),
                        ], secim: $siralama, varsayilan: "yeni", k: k)
                    }
                }
                .scrollIndicators(.hidden)

                if l.isEmpty {
                    Text("Yolculuk yok")
                        .font(.system(size: 14 * k, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30 * k)
                }

                if siralama == "yeni" {
                    ForEach(Array(gunler.enumerated()), id: \.element.key) { i, g in
                        VStack(alignment: .leading, spacing: 8 * k) {
                            HStack {
                                Text(oyun.gunTarihi(g.key)).font(.system(size: 15 * k, weight: .heavy))
                                Text("\(g.value.count) yolculuk").font(.system(size: 11.5 * k)).foregroundStyle(.secondary)
                                Spacer()
                                KazancMetni(kurus: g.value.reduce(0) { $0 + $1.kazancKurus }, boyut: 15 * k)
                            }
                            ForEach(g.value) { y in YolculukSatiri(y: y, oyun: oyun, k: k) }
                        }
                        .sirketKarti(k)
                        .siraylaBelir(i)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8 * k) {
                        ForEach(l) { y in YolculukSatiri(y: y, oyun: oyun, k: k, gunGoster: true) }
                    }
                    .sirketKarti(k)
                }
            }
            .padding(12 * k)
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: l.map(\.id))
        }
        .scrollIndicators(.hidden)
    }
}

struct YolculukSatiri: View {
    let y: BenimYolculugum
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    var plakaGoster = true
    var gunGoster = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5 * k) {
            HStack(spacing: 8 * k) {
                Text(gunGoster ? "\(oyun.gunTarihi(y.gun)) \(y.saat)" : y.saat)
                    .font(.system(size: 12 * k, weight: .bold).monospacedDigit())
                    .foregroundStyle(Renkler.ana)
                Text(y.yolcuAdi).font(.system(size: 13.5 * k, weight: .bold)).lineLimit(1)
                Spacer(minLength: 0)
                KazancMetni(kurus: y.kazancKurus, boyut: 14 * k)
            }
            HStack(spacing: 6 * k) {
                Circle().fill(Renkler.alis).frame(width: 6 * k, height: 6 * k)
                Text(y.alis.ad).lineLimit(1)
                Image(systemName: "arrow.right").font(.system(size: 9 * k, weight: .bold))
                Circle().fill(Renkler.varis).frame(width: 6 * k, height: 6 * k)
                Text(y.varis.ad).lineLimit(1)
            }
            .font(.system(size: 11.5 * k))
            .foregroundStyle(.secondary)
            HStack(spacing: 10 * k) {
                Text(Bicim.km(y.mesafeM))
                Text(Bicim.dakika(y.sureDk))
                if y.firmaPayiKurus > 0 { Text("Firma payı \(Bicim.para(y.firmaPayiKurus))") }
                Spacer(minLength: 0)
                if plakaGoster, let p = y.plaka { PlakaGorunumu(plaka: p, boy: 0.7 * k) }
            }
            .font(.system(size: 10.5 * k, weight: .medium).monospacedDigit())
            .foregroundStyle(.secondary)
            Divider().opacity(0.25)
        }
    }
}

// MARK: - Yakıt

/// Bütün aktif arabalar alt alta: depo durumu, doldurma tutarı; tek tek ya da seçip toplu doldurma.
struct YakitSekmesi: View {
    let veri: SirketimVerisi
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    let yenile: () async -> Void
    @State private var secili: Set<String> = []
    @State private var siralama = "az"
    @State private var dolan = 0

    private func eksik(_ a: SirketAraci) -> Double { max(0, a.model.depo - yakit(a)) }
    /// Oyuncunun sürdüğü arabanın yakıtı canlı durumdan (yolculukta azalır).
    private func yakit(_ a: SirketAraci) -> Double {
        a.kullanan == "oyuncu" ? (oyun.durum?.yakit?.litre ?? a.yakitL) : a.yakitL
    }
    private func tutar(_ a: SirketAraci) -> Int {
        Int((eksik(a) * Double(veri.yakitFiyatlari[a.model.yakit] ?? 0)).rounded())
    }

    var body: some View {
        var l = veri.arabalar.filter(\.aktif)
        switch siralama {
        case "az": l.sort { yakit($0) / max($0.model.depo, 1) < yakit($1) / max($1.model.depo, 1) }
        case "tutar": l.sort { tutar($0) > tutar($1) }
        default: l.sort { $0.plaka < $1.plaka }
        }
        let doldurulabilir = l.filter { eksik($0) >= 0.01 }
        let seciliListe = l.filter { secili.contains($0.id) && eksik($0) >= 0.01 }
        let seciliTutar = seciliListe.reduce(0) { $0 + tutar($1) }
        let para = oyun.durum?.paraKurus ?? 0

        return VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 10 * k) {
                    HStack {
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                let hepsi = Set(doldurulabilir.map(\.id))
                                secili = secili.isSuperset(of: hepsi) && !hepsi.isEmpty ? [] : hepsi
                            }
                        } label: {
                            let hepsiSecili = !doldurulabilir.isEmpty && secili.isSuperset(of: doldurulabilir.map(\.id))
                            Label(hepsiSecili ? "Seçimi kaldır" : "Tümünü seç",
                                  systemImage: hepsiSecili ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 13 * k, weight: .bold))
                                .foregroundStyle(Renkler.ana)
                        }
                        .disabled(doldurulabilir.isEmpty)
                        Spacer()
                        FiltreCipi(baslik: "Sırala", secenekler: [
                            .init(deger: "az", ad: "En boş depo"),
                            .init(deger: "tutar", ad: "En pahalı dolum"),
                            .init(deger: "plaka", ad: "Plaka"),
                        ], secim: $siralama, varsayilan: "az", k: k)
                    }

                    if l.isEmpty {
                        Text("Araba yok")
                            .font(.system(size: 14 * k, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 30 * k)
                    }
                    ForEach(Array(l.enumerated()), id: \.element.id) { i, a in
                        YakitSatiri(arac: a, yakit: yakit(a), eksik: eksik(a), tutar: tutar(a),
                                    secili: secili.contains(a.id), isleniyor: oyun.isleniyor, k: k,
                                    sec: {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                            if secili.contains(a.id) { secili.remove(a.id) } else { secili.insert(a.id) }
                                        }
                                    },
                                    doldur: { doldur([a.id]) })
                            .siraylaBelir(i)
                    }
                }
                .padding(12 * k)
                .padding(.bottom, 70 * k)
            }
            .scrollIndicators(.hidden)
        }
        .overlay(alignment: .bottom) {
            if !seciliListe.isEmpty {
                Button { doldur(seciliListe.map(\.id)) } label: {
                    HStack(spacing: 8 * k) {
                        Image(systemName: "fuelpump.fill")
                        Text("\(seciliListe.count) arabayı doldur")
                        Spacer(minLength: 0)
                        Text(Bicim.para(seciliTutar))
                            .contentTransition(.numericText(value: Double(seciliTutar)))
                    }
                    .font(.system(size: 15 * k, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18 * k)
                    .frame(height: 50 * k)
                    .background(Capsule().fill(seciliTutar > para ? AnyShapeStyle(Color.orange) : AnyShapeStyle(Renkler.ana)))
                    .shadow(color: Renkler.ana.opacity(0.4), radius: 12 * k, y: 4 * k)
                }
                .buttonStyle(BasmaStili())
                .disabled(oyun.isleniyor)
                .padding(.horizontal, 12 * k)
                .padding(.bottom, 8 * k)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.82), value: seciliListe.isEmpty)
        .sensoryFeedback(.success, trigger: dolan)
    }

    private func doldur(_ idler: [String]) {
        Task {
            if await oyun.yakitDoldur(idler) {
                dolan += 1
                withAnimation { secili.subtract(idler) }
                await yenile()
            }
        }
    }
}

struct YakitSatiri: View {
    let arac: SirketAraci
    let yakit: Double
    let eksik: Double
    let tutar: Int
    let secili: Bool
    let isleniyor: Bool
    let k: CGFloat
    let sec: () -> Void
    let doldur: () -> Void

    var body: some View {
        let oran = arac.model.depo > 0 ? min(1, yakit / arac.model.depo) : 0
        let dolu = eksik < 0.01
        let renk: Color = oran < 0.15 ? Renkler.varis : (oran < 0.4 ? .orange : Renkler.para)
        HStack(spacing: 12 * k) {
            Button(action: sec) {
                Image(systemName: secili ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22 * k, weight: .semibold))
                    .foregroundStyle(secili ? Renkler.ana : Color.secondary)
                    .symbolEffect(.bounce, value: secili)
            }
            .buttonStyle(.plain)
            .disabled(dolu)
            .opacity(dolu ? 0.3 : 1)

            VStack(alignment: .leading, spacing: 6 * k) {
                HStack(spacing: 8 * k) {
                    PlakaGorunumu(plaka: arac.plaka, boy: 0.8 * k)
                    Text(arac.model.ad).font(.system(size: 13 * k, weight: .bold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Label(arac.kullananAdi, systemImage: arac.kullananSimgesi)
                        .font(.system(size: 10.5 * k, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                IlerlemeCubugu(oran: oran, renk: renk)
                    .animation(.spring(response: 0.7, dampingFraction: 0.8), value: oran)
                HStack {
                    Text("\(Bicim.litre(yakit)) / \(Bicim.litre(arac.model.depo)) · \(arac.model.yakitAdi)")
                        .contentTransition(.numericText())
                    Spacer()
                    if !dolu { Text("+\(Bicim.litre(eksik)) · \(Bicim.para(tutar))") }
                }
                .font(.system(size: 11 * k, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
            }

            Button(action: doldur) {
                Image(systemName: dolu ? "checkmark" : "fuelpump.fill")
                    .font(.system(size: 15 * k, weight: .bold))
                    .foregroundStyle(dolu ? Color.secondary : Color.black)
                    .frame(width: 40 * k, height: 40 * k)
                    .background(Circle().fill(dolu ? AnyShapeStyle(Color.white.opacity(0.08)) : AnyShapeStyle(Renkler.ana)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(BasmaStili())
            .disabled(dolu || isleniyor)
        }
        .sirketKarti(k)
        .overlay(RoundedRectangle(cornerRadius: 20 * k, style: .continuous)
            .stroke(Renkler.ana, lineWidth: secili ? 1.5 : 0)
            .animation(.easeOut(duration: 0.2), value: secili))
    }
}
