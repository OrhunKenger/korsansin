import SwiftUI

// Rent a car ekranları. Fiyat, filo ve kurallar sunucuda; burada sadece gösterilir.
// Haritadaki şube kartı ile telefondaki Kiralama uygulaması aynı şube/ilan ekranlarını kullanır.
// Görsel dil: koyu sahne, firmanın rengiyle yanan ışık, dükkân ve arabalar büyük vitrinde.

// MARK: - Haritadaki şube kartı

struct SubeKarti: View {
    let subeId: Int
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let kapat: () -> Void
    @State private var bilgi: SubeIlanlari?

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                DukkanSahnesi(firma: bilgi?.sube.firma, ust: 14, alt: 52)
                LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.92)],
                               startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 3) {
                    Text(bilgi?.sube.firma.ad ?? "Rent a Car")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                    Text(altBaslik)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .contentTransition(.opacity)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .frame(height: 196)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button(action: kapat) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .padding(10)
            }

            if let b = bilgi {
                HStack(spacing: 10) {
                    if !b.yerinde {
                        KucukTus(baslik: "Yol tarifi", simge: "arrow.triangle.turn.up.right.diamond.fill",
                                 acik: oyun.durum?.kiralama != nil && oyun.durum?.gidis == nil && !oyun.isleniyor) {
                            Task { if await oyun.subeyeGit(b.sube.id) { kapat() } }
                        }
                    }
                    KucukTus(baslik: b.yerinde ? "Arabaları gör" : "Uygulamadan bak", simge: "car.2.fill",
                             vurgulu: b.yerinde, acik: true) {
                        harita.subeSayfasi = SubeSecimi(id: b.sube.id)
                    }
                }
                .padding(12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .cam(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: bilgi)
        .task { await yukle() }
        .onChange(of: oyun.durum?.arac) { _, _ in Task { await yukle() } }
    }

    private var altBaslik: String {
        guard let b = bilgi else { return "Rent a Car" }
        var parca = [b.sube.ilce, b.sube.firma.buyuk ? "Zincir" : "Yerel", "\(b.ilanlar.count) araba"]
        if b.yerinde {
            parca.append("Buradasın")
        } else if let m = b.sube.mesafeM {
            parca.append(Bicim.km(m))
        }
        return parca.joined(separator: " · ")
    }

    private func yukle() async {
        do { bilgi = try await Sunucu.subeIlanlari(subeId) } catch { oyun.hataGoster(error) }
    }
}

struct KucukTus: View {
    let baslik: String
    let simge: String
    var vurgulu = false
    let acik: Bool
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 7) {
                Image(systemName: simge)
                Text(baslik)
            }
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(vurgulu ? .black : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background {
                if vurgulu {
                    Capsule().fill(Renkler.ana)
                } else {
                    Capsule().fill(.thinMaterial)
                }
            }
        }
        .buttonStyle(BasmaStili())
        .disabled(!acik)
        .opacity(acik ? 1 : 0.45)
    }
}

// MARK: - Şubenin arabaları (haritadan açılan sayfa)

struct SubeSayfasi: View {
    let subeId: Int
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    @Environment(\.dismiss) private var kapat

    var body: some View {
        NavigationStack {
            SubeIlanEkrani(subeId: subeId, oyun: oyun) {
                harita.seciliYer = nil
                kapat()
            }
        }
        .environment(\.colorScheme, .dark)
    }
}

/// Şubenin bugünkü arabaları: üstte dükkân afişi, altta sınıf sınıf vitrin rafları.
struct SubeIlanEkrani: View {
    let subeId: Int
    @ObservedObject var oyun: OyunDeposu
    var kucuk = false  // telefon ekranında daha küçük
    let kiralandi: () -> Void
    @State private var bilgi: SubeIlanlari?
    @State private var hata: String?

    private var s: CGFloat { kucuk ? 0.8 : 1 }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let b = bilgi {
                        SubeAfisi(bilgi: b, genislik: geo.size.width, s: s)

                        VStack(alignment: .leading, spacing: 26 * s) {
                            if let one = oneCikan(b) {
                                NavigationLink {
                                    KiralamaFormu(bilgi: b, ilan: one, oyun: oyun, kucuk: kucuk, kiralandi: kiralandi)
                                } label: {
                                    OneCikanKart(ilan: one, firma: b.sube.firma, s: s)
                                }
                                .buttonStyle(BasmaStili())
                                .padding(.horizontal, 16 * s)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }

                            ForEach(gruplar(b)) { grup in
                                VitrinRafi(grup: grup, bilgi: b, oyun: oyun, kucuk: kucuk, s: s, kiralandi: kiralandi)
                            }

                            if b.ilanlar.isEmpty {
                                Text("Boşta araba yok")
                                    .font(.system(size: 15 * s, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.top, 20 * s)
                            }
                        }
                        .padding(.top, 6 * s)
                        .padding(.bottom, 30 * s)
                    } else if let hata {
                        Text(hata)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 120)
                    } else {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 160)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
            .background(Color.black)
        }
        .background(Color.black)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let b = try await Sunucu.subeIlanlari(subeId)
                withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { bilgi = b }
            } catch {
                hata = error.localizedDescription
            }
        }
    }

    /// Vitrine çıkan araba: en pahalı sabit fiyatlı; yoksa ilk ilan.
    private func oneCikan(_ b: SubeIlanlari) -> Ilan? {
        b.ilanlar.filter { $0.tur == "sabit" }.max { $0.gunlukKurus < $1.gunlukKurus } ?? b.ilanlar.first
    }

    private func gruplar(_ b: SubeIlanlari) -> [IlanGrubu] {
        [("luks", "Lüks"), ("orta", "Orta sınıf"), ("ekonomi", "Ekonomi")].compactMap { anahtar, ad in
            let liste = b.ilanlar.filter { $0.model.sinif == anahtar }
            return liste.isEmpty ? nil : IlanGrubu(id: anahtar, ad: ad, ilanlar: liste)
        }
    }
}

struct IlanGrubu: Identifiable {
    let id: String
    let ad: String
    let ilanlar: [Ilan]
}

/// Dükkân afişi: tam genişlik, firmanın ışığı, aşağı çekince büyür, kaydırınca yavaş kayar.
struct SubeAfisi: View {
    let bilgi: SubeIlanlari
    let genislik: CGFloat
    let s: CGFloat

    var body: some View {
        let firma = bilgi.sube.firma
        let yazi: CGFloat = 128 * s
        let ust: CGFloat = 64 * s
        let dukkan = firma.buyuk ? genislik * 0.96 / DukkanGorseli.buyuk.oran
                                 : genislik * 0.66 / DukkanGorseli.kucuk.oran
        let boy = ust + dukkan + yazi

        ZStack(alignment: .bottomLeading) {
            DukkanSahnesi(firma: firma, ust: ust, alt: yazi - 18 * s, doluluk: 0.96)
            LinearGradient(stops: [.init(color: .clear, location: 0.45),
                                   .init(color: .black.opacity(0.75), location: 0.78),
                                   .init(color: .black, location: 1)],
                           startPoint: .top, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 8 * s) {
                Text("\(firma.buyuk ? "Zincir" : "Yerel") · \(bilgi.sube.ilce)".uppercased(with: Locale(identifier: "tr")))
                    .font(.system(size: 12 * s, weight: .heavy))
                    .tracking(1.6 * s)
                    .foregroundStyle(firma.renkDegeri.isikli)
                Text(firma.ad)
                    .font(.system(size: 34 * s, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.7), radius: 10, y: 3)
                ScrollView(.horizontal) {
                    HStack(spacing: 6 * s) {
                        FiyatEtiketi(yerinde: bilgi.yerinde, kucuk: s < 1)
                        Cip(metin: "\(bilgi.ilanlar.count) araba", simge: "car.2.fill", s: s)
                        if bilgi.yerinde {
                            Cip(metin: "Buradasın", simge: "mappin.and.ellipse", s: s)
                        } else if let m = bilgi.sube.mesafeM {
                            Cip(metin: Bicim.km(m), simge: "location.fill", s: s)
                        }
                        if firma.turler.contains("pay") {
                            Cip(metin: "Kazançtan pay", simge: "percent", s: s, renk: .orange)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(.horizontal, 16 * s)
            .padding(.bottom, 10 * s)
        }
        .frame(width: genislik, height: boy)
        .clipped()
        .visualEffect { icerik, vekil in
            let y = vekil.frame(in: .scrollView).minY
            let buyu = y > 0 ? 1 + y / max(boy, 1) : 1
            return icerik
                .scaleEffect(CGSize(width: buyu, height: buyu), anchor: .bottom)
                .offset(y: y > 0 ? 0 : -y * 0.45)
        }
    }
}

/// Küçük bilgi hapı.
struct Cip: View {
    let metin: String
    let simge: String
    let s: CGFloat
    var renk: Color = .white

    var body: some View {
        Label(metin, systemImage: simge)
            .font(.system(size: 11.5 * s, weight: .bold))
            .foregroundStyle(renk)
            .padding(.horizontal, 9 * s)
            .padding(.vertical, 5 * s)
            .background(Capsule().fill(.white.opacity(0.12)))
            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
    }
}

/// Şubede mi uygulamadan mı bakılıyor: fiyatlar ona göre.
struct FiyatEtiketi: View {
    let yerinde: Bool
    var kucuk = false

    var body: some View {
        Label(yerinde ? "Şube fiyatı" : "Uygulama fiyatı",
              systemImage: yerinde ? "storefront.fill" : "iphone")
            .font(.system(size: kucuk ? 9.5 : 11.5, weight: .heavy))
            .foregroundStyle(yerinde ? Color.black : Color.white)
            .padding(.horizontal, kucuk ? 7 : 9)
            .padding(.vertical, kucuk ? 4 : 5)
            .background(Capsule().fill(yerinde ? Renkler.ana : Color.blue))
    }
}

/// Bir sınıfın arabaları: yana kayan büyük vitrin kartları.
struct VitrinRafi: View {
    let grup: IlanGrubu
    let bilgi: SubeIlanlari
    @ObservedObject var oyun: OyunDeposu
    let kucuk: Bool
    let s: CGFloat
    let kiralandi: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * s) {
            HStack(alignment: .firstTextBaseline, spacing: 8 * s) {
                Text(grup.ad)
                    .font(.system(size: 20 * s, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(grup.ilanlar.count)")
                    .font(.system(size: 14 * s, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 16 * s)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 12 * s) {
                    ForEach(grup.ilanlar) { ilan in
                        NavigationLink {
                            KiralamaFormu(bilgi: bilgi, ilan: ilan, oyun: oyun, kucuk: kucuk, kiralandi: kiralandi)
                        } label: {
                            IlanKarti(ilan: ilan, firma: bilgi.sube.firma, s: s)
                        }
                        .buttonStyle(BasmaStili())
                        .scrollTransition(.interactive) { icerik, evre in
                            icerik
                                .scaleEffect(CGSize(width: evre.isIdentity ? 1 : 0.9, height: evre.isIdentity ? 1 : 0.9))
                                .opacity(evre.isIdentity ? 1 : 0.55)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 16 * s, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }
}

/// Raftaki tek araba.
struct IlanKarti: View {
    let ilan: Ilan
    let firma: FirmaOzeti
    let s: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AracVitrini(model: ilan.model, renk: ilan.renk, isik: firma.renkDegeri)
                .frame(width: 232 * s, height: 128 * s)
                .overlay(alignment: .topLeading) {
                    if ilan.tur == "pay" {
                        Cip(metin: "Kazançtan pay", simge: "percent", s: s * 0.9, renk: .orange)
                            .padding(8 * s)
                    }
                }
            VStack(alignment: .leading, spacing: 3 * s) {
                Text(ilan.model.ad)
                    .font(.system(size: 16 * s, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(String(ilan.yil)) · \(Bicim.kmSayisi(ilan.km)) · \(ilan.renkAdi)")
                    .font(.system(size: 11.5 * s, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline) {
                    FiyatYazisi(ilan: ilan, s: s)
                    Spacer(minLength: 4)
                    Label(ilan.model.yakitAdi, systemImage: ilan.model.yakit == "elektrik" ? "bolt.fill" : "fuelpump.fill")
                        .font(.system(size: 10.5 * s, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                .padding(.top, 3 * s)
            }
            .padding(.horizontal, 12 * s)
            .padding(.vertical, 11 * s)
        }
        .frame(width: 232 * s)
        .background(Color(white: 0.09))
        .clipShape(RoundedRectangle(cornerRadius: 20 * s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20 * s, style: .continuous)
            .stroke(LinearGradient(colors: [firma.renkDegeri.opacity(0.55), .white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
    }
}

/// Günlük fiyat ya da kazançtan pay oranı.
struct FiyatYazisi: View {
    let ilan: Ilan
    let s: CGFloat

    var body: some View {
        if ilan.tur == "pay" {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: "%\(Int((ilan.payOrani * 100).rounded()))")
                    .font(.system(size: 18 * s, weight: .black, design: .rounded))
                    .foregroundStyle(.orange)
                Text("kazançtan")
                    .font(.system(size: 10.5 * s, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(Bicim.para(ilan.gunlukKurus))
                    .font(.system(size: 18 * s, weight: .black, design: .rounded))
                    .foregroundStyle(Renkler.para)
                Text("/gün")
                    .font(.system(size: 10.5 * s, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

/// Şubenin vitrindeki arabası: tam genişlik, büyük.
struct OneCikanKart: View {
    let ilan: Ilan
    let firma: FirmaOzeti
    let s: CGFloat

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AracVitrini(model: ilan.model, renk: ilan.renk, isik: firma.renkDegeri, doluluk: 0.74)
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4 * s) {
                    Label("Vitrin", systemImage: "sparkles")
                        .font(.system(size: 11 * s, weight: .heavy))
                        .tracking(1 * s)
                        .foregroundStyle(firma.renkDegeri.isikli)
                    Text(ilan.model.ad)
                        .font(.system(size: 24 * s, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(String(ilan.yil)) · \(Bicim.kmSayisi(ilan.km)) · \(ilan.model.sinifAdi)")
                        .font(.system(size: 12 * s, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 8)
                FiyatYazisi(ilan: ilan, s: s * 1.1)
            }
            .padding(14 * s)
        }
        .frame(height: 210 * s)
        .clipShape(RoundedRectangle(cornerRadius: 24 * s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24 * s, style: .continuous)
            .stroke(LinearGradient(colors: [firma.renkDegeri.opacity(0.7), .white.opacity(0.05)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: firma.renkDegeri.opacity(0.3), radius: 22, y: 10)
    }
}

// MARK: - Araba vitrini

/// Koyu showroom: üstten spot ışığı, zeminde gölge, arabanın üstünden geçen parıltı.
/// Görseli olmayan modelde çizilmiş simge.
struct AracVitrini: View {
    let model: ModelOzeti
    var renk: String? = nil
    var isik: Color = .white
    var doluluk: CGFloat = 0.8  // arabanın genişliğe oranı
    var parilti = true
    @State private var kay = false

    var body: some View {
        GeometryReader { g in
            let en = g.size.width
            let boy = g.size.height
            ZStack {
                LinearGradient(colors: [Color(white: 0.17), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [isik.opacity(0.45), isik.opacity(0.10), .clear],
                               center: .init(x: 0.5, y: 0.55), startRadius: 0, endRadius: max(en, boy) * 0.62)
                RadialGradient(colors: [.white.opacity(0.22), .clear],
                               center: .init(x: 0.5, y: 0.5), startRadius: 0, endRadius: min(en, boy) * 0.7)
                araba(en: en, boy: boy)
                if parilti {
                    LinearGradient(colors: [.clear, .white.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: en * 0.3, height: boy * 2)
                        .rotationEffect(.degrees(18))
                        .offset(x: kay ? en * 1.1 : -en * 1.1)
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: en, height: boy)
        }
        .clipped()
        .onAppear {
            guard parilti else { return }
            withAnimation(.easeInOut(duration: 2.6).delay(Double.random(in: 0...1.2))
                .repeatForever(autoreverses: false)) { kay = true }
        }
    }

    @ViewBuilder
    private func araba(en: CGFloat, boy: CGFloat) -> some View {
        if let ad = AracGorseli.ad(modelId: model.id, renk: renk) {
            // Görselin burnu yukarı; yan yatırılır. Yan yatınca boy ≈ uzunluğun yarısı.
            let uzun = min(en * doluluk, boy * 0.86 / 0.5)
            ZStack {
                Capsule()
                    .fill(.black.opacity(0.75))
                    .frame(width: uzun * 0.98, height: uzun * 0.44)
                    .blur(radius: uzun * 0.05)
                    .offset(y: uzun * 0.04)
                Image(ad)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: uzun * 0.5, height: uzun)
                    .rotationEffect(.degrees(90))
                    .shadow(color: .black.opacity(0.5), radius: uzun * 0.02, y: uzun * 0.012)
            }
        } else {
            Image(systemName: model.yakit == "elektrik" ? "bolt.car.fill" : "car.side.fill")
                .font(.system(size: min(boy * 0.5, en * 0.32), weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.6), radius: 10, y: 6)
        }
    }
}

/// Küçük kare araba simgesi (listeler için).
struct AracSimgesi: View {
    let model: ModelOzeti
    let boy: CGFloat
    var renk: String? = nil

    var body: some View {
        AracVitrini(model: model, renk: renk, parilti: false)
            .frame(width: boy, height: boy)
            .clipShape(RoundedRectangle(cornerRadius: boy * 0.26, style: .continuous))
    }
}

// MARK: - Kiralama formu

struct KiralamaFormu: View {
    let bilgi: SubeIlanlari
    let ilan: Ilan
    @ObservedObject var oyun: OyunDeposu
    var kucuk = false
    let kiralandi: () -> Void
    @State private var gun = 1
    @State private var onay = 0
    /// Arabası olan oyuncu: yeni arabayı kendisi mi sürecek, boşta mı bekleyecek.
    @State private var kullanim = "ben"

    private var s: CGFloat { kucuk ? 0.8 : 1 }

    var body: some View {
        let toplam = bilgi.toplam(ilan, gun: gun)
        let para = oyun.durum?.paraKurus ?? 0
        let yeter = toplam <= para
        let degisim = oyun.durum?.kiralama != nil
        let firma = bilgi.sube.firma

        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    // Afiş: araba tam genişlik
                    ZStack(alignment: .bottomLeading) {
                        AracVitrini(model: ilan.model, renk: ilan.renk, isik: firma.renkDegeri, doluluk: 0.84)
                            .padding(.top, 40 * s)
                            .background(Color(white: 0.04))
                        LinearGradient(stops: [.init(color: .clear, location: 0.5),
                                               .init(color: .black, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                        VStack(alignment: .leading, spacing: 6 * s) {
                            Text("\(ilan.model.sinifAdi) · \(firma.ad)".uppercased(with: Locale(identifier: "tr")))
                                .font(.system(size: 11.5 * s, weight: .heavy))
                                .tracking(1.4 * s)
                                .foregroundStyle(firma.renkDegeri.isikli)
                                .lineLimit(1)
                            Text(ilan.model.ad)
                                .font(.system(size: 32 * s, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            HStack(spacing: 6 * s) {
                                Cip(metin: String(ilan.yil), simge: "calendar", s: s)
                                Cip(metin: Bicim.kmSayisi(ilan.km), simge: "road.lanes", s: s)
                                Cip(metin: ilan.renkAdi, simge: "paintpalette.fill", s: s)
                                FiyatEtiketi(yerinde: bilgi.yerinde, kucuk: kucuk)
                            }
                        }
                        .padding(.horizontal, 16 * s)
                        .padding(.bottom, 6 * s)
                    }
                    .frame(width: geo.size.width, height: geo.size.width * 0.78)
                    .clipped()
                    .visualEffect { icerik, vekil in
                        let y = vekil.frame(in: .scrollView).minY
                        let buyu = y > 0 ? 1 + y / 400 : 1
                        return icerik
                            .scaleEffect(CGSize(width: buyu, height: buyu), anchor: .bottom)
                            .offset(y: y > 0 ? 0 : -y * 0.4)
                    }

                    VStack(spacing: 16 * s) {
                        OzellikIzgarasi(model: ilan.model, kucuk: kucuk)

                        if ilan.tur == "sabit" {
                            GunSecici(gun: $gun, enCok: bilgi.enCokGun, indirim: bilgi.indirim(gun), kucuk: kucuk)
                            HStack(alignment: .firstTextBaseline) {
                                Text("Toplam").foregroundStyle(.secondary)
                                Spacer()
                                Text(Bicim.para(toplam))
                                    .font(.system(size: 28 * s, weight: .black, design: .rounded))
                                    .foregroundStyle(yeter ? Renkler.para : Renkler.varis)
                                    .contentTransition(.numericText())
                            }
                            .animation(.snappy, value: toplam)
                        } else {
                            GunSecici(gun: $gun, enCok: bilgi.enCokGun, indirim: 0, kucuk: kucuk)
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: "Firma payı").foregroundStyle(.secondary)
                                Spacer()
                                Text(verbatim: "%\(Int((ilan.payOrani * 100).rounded())) · peşin yok")
                                    .font(.system(size: 20 * s, weight: .black, design: .rounded))
                                    .foregroundStyle(.orange)
                            }
                        }

                        if degisim {
                            Picker("", selection: $kullanim) {
                                Text("Ben süreceğim").tag("ben")
                                Text("Boşta beklesin").tag("bos")
                            }
                            .pickerStyle(.segmented)
                            .disabled(!oyun.arabaDegisebilir)
                            .onAppear { if !oyun.arabaDegisebilir { kullanim = "bos" } }
                            .sensoryFeedback(.selection, trigger: kullanim)
                        }

                        AnaTus(baslik: yeter ? "Kirala" : "Paran yetmiyor", acik: yeter && !oyun.isleniyor) {
                            Task {
                                if await oyun.kirala(subeId: bilgi.sube.id, ilanNo: ilan.no, gun: gun,
                                                     yerinde: bilgi.yerinde, kullanim: degisim ? kullanim : "ben") {
                                    onay += 1
                                    kiralandi()
                                }
                            }
                        }
                        .sensoryFeedback(.success, trigger: onay)
                    }
                    .padding(16 * s)
                    .padding(.bottom, 20 * s)
                }
            }
            .scrollIndicators(.hidden)
            .ignoresSafeArea(edges: .top)
            .background(Color.black)
        }
        .background(Color.black)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension Ilan {
    var renkAdi: String {
        ["beyaz": "Beyaz", "gri": "Gri", "siyah": "Siyah", "gumus": "Gümüş",
         "lacivert": "Lacivert", "kirmizi": "Kırmızı"][renk ?? "beyaz"] ?? "Beyaz"
    }
}

extension Color {
    /// Koyu zeminde okunur olsun diye firmanın renginin açılmış hali.
    var isikli: Color {
        let u = UIColor(self)
        var h: CGFloat = 0, d: CGFloat = 0, p: CGFloat = 0, a: CGFloat = 0
        guard u.getHue(&h, saturation: &d, brightness: &p, alpha: &a) else { return self }
        return Color(hue: h, saturation: min(d, 0.75), brightness: max(p, 0.92))
    }
}


struct OzellikIzgarasi: View {
    let model: ModelOzeti
    var kucuk = false

    var body: some View {
        let ogeler: [(String, String, String)] = [
            ("fuelpump.fill", model.yakitAdi, "Yakıt"),
            ("gauge.with.dots.needle.50percent", model.tuketimMetni, "Tüketim"),
            ("drop.fill", model.yakit == "elektrik" ? "\(Int(model.depo)) kWh" : "\(Int(model.depo)) L", "Depo"),
            ("star.fill", model.sinifAdi, "Sınıf"),
            ("sofa.fill", String(repeating: "●", count: model.konfor) + String(repeating: "○", count: 5 - model.konfor), "Konfor"),
            ("wrench.and.screwdriver.fill",
             String(repeating: "●", count: model.dayaniklilik) + String(repeating: "○", count: 5 - model.dayaniklilik),
             "Dayanıklılık"),
        ]
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(ogeler.indices, id: \.self) { i in
                let o = ogeler[i]
                HStack(spacing: 8) {
                    Image(systemName: o.0)
                        .font(.system(size: kucuk ? 11 : 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(o.2).font(.system(size: kucuk ? 9 : 10.5)).foregroundStyle(.secondary)
                        Text(o.1).font(.system(size: kucuk ? 11.5 : 13.5, weight: .semibold)).lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.thinMaterial))
            }
        }
    }
}

/// Gün seçici: eksi/artı ve hızlı kademeler (indirimin başladığı günler).
struct GunSecici: View {
    @Binding var gun: Int
    let enCok: Int
    let indirim: Double
    var kucuk = false

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { gun = max(1, gun - 1) } label: { Image(systemName: "minus") }
                    .buttonStyle(YuvarlakTus())
                Spacer()
                VStack(spacing: 2) {
                    Text("\(gun) gün")
                        .font(.system(size: kucuk ? 20 : 26, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: Double(gun)))
                    Text(verbatim: indirim > 0 ? "%\(Int((indirim * 100).rounded())) indirim" : " ")
                        .font(.system(size: kucuk ? 10 : 12, weight: .bold))
                        .foregroundStyle(Renkler.para)
                }
                Spacer()
                Button { gun = min(enCok, gun + 1) } label: { Image(systemName: "plus") }
                    .buttonStyle(YuvarlakTus())
            }
            HStack(spacing: 6) {
                ForEach([1, 3, 7, 30].filter { $0 <= enCok }, id: \.self) { g in
                    Button("\(g) gün") { gun = g }
                        .font(.system(size: kucuk ? 11 : 13, weight: .bold))
                        .foregroundStyle(gun == g ? .black : .primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(gun == g ? AnyShapeStyle(Renkler.ana) : AnyShapeStyle(Material.thinMaterial)))
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.thinMaterial))
        .animation(.snappy, value: gun)
        .sensoryFeedback(.selection, trigger: gun)
    }
}

struct YuvarlakTus: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.thinMaterial))
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Dükkân

/// Rent a car dükkânı: zincir firmalar modern cam cephe, yereller eski dükkân (Gemini görselleri).
/// Tabeladaki firma adı kodla, firmanın rengiyle, ışıklı yazılır. Verilen genişlikte çizilir.
struct DukkanGorseli: View {
    let firma: FirmaOzeti?
    let genislik: CGFloat

    /// Görselin en-boy oranı ve tabelanın görsel içindeki yeri (oran: x, y, genişlik, yükseklik).
    struct Olcu {
        let ad: String
        let oran: CGFloat
        let tabela: CGRect
    }

    static let buyuk = Olcu(ad: "rentacar-buyuk", oran: 2188.0 / 1014.0,
                            tabela: CGRect(x: 0.3144, y: 0.0957, width: 0.3716, height: 0.1943))
    static let kucuk = Olcu(ad: "rentacar-kucuk", oran: 1613.0 / 1430.0,
                            tabela: CGRect(x: 0.2244, y: 0.1846, width: 0.5542, height: 0.1077))

    static func olcu(_ firma: FirmaOzeti?) -> Olcu { (firma?.buyuk ?? true) ? buyuk : kucuk }

    var body: some View {
        let o = Self.olcu(firma)
        let g = genislik
        let y = g / o.oran
        let t = o.tabela
        let renk = firma?.renkDegeri ?? Color(OyunKatmanlari.rentacarRengi)

        ZStack(alignment: .topLeading) {
            Image(o.ad)
                .resizable()
                .interpolation(.high)
                .frame(width: g, height: y)

            Text(firma?.ad ?? "Rent a Car")
                .font(.system(size: y * t.height * 0.55, weight: .black, design: .rounded))
                .foregroundStyle(renk)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .shadow(color: renk.opacity(0.55), radius: y * t.height * 0.12)
                .padding(.horizontal, g * t.width * 0.06)
                .frame(width: g * t.width, height: y * t.height)
                .offset(x: g * t.minX, y: y * t.minY)
        }
        .frame(width: g, height: y)
    }
}

/// Küçük kare dükkân simgesi (panellerde).
struct RentacarCephesi: View {
    let firma: FirmaOzeti?
    let boy: CGFloat

    var body: some View {
        let o = DukkanGorseli.olcu(firma)
        DukkanGorseli(firma: firma, genislik: o.oran >= 1 ? boy : boy * o.oran)
            .frame(width: boy, height: boy)
    }
}

/// Dükkân sahnesi: koyu zemin, firmanın rengiyle yanan ışık, kaldırımda gölge, ortada dükkân.
/// Verilen çerçeveyi doldurur; üst/alt boşluk yazılara yer bırakır.
struct DukkanSahnesi: View {
    let firma: FirmaOzeti?
    var ust: CGFloat = 0
    var alt: CGFloat = 0
    var doluluk: CGFloat = 0.92
    @State private var gir = false
    @State private var nefes = false

    var body: some View {
        GeometryReader { g in
            let o = DukkanGorseli.olcu(firma)
            let alanY = max(1, g.size.height - ust - alt)
            let w = min(g.size.width * doluluk, alanY * o.oran)
            let h = w / o.oran
            let renk = firma?.renkDegeri ?? Color(OyunKatmanlari.rentacarRengi)
            let merkezY = ust + alanY - h / 2

            ZStack {
                Color.black
                RadialGradient(colors: [renk.opacity(0.85), renk.opacity(0.22), .clear],
                               center: .init(x: 0.5, y: merkezY / max(g.size.height, 1)),
                               startRadius: 0, endRadius: max(g.size.width, g.size.height) * 0.7)
                    .scaleEffect(nefes ? 1.1 : 0.94)
                    .opacity(nefes ? 1 : 0.8)
                // Işık huzmeleri
                ForEach(0..<3, id: \.self) { i in
                    LinearGradient(colors: [.white.opacity(0.10), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(width: w * 0.16, height: g.size.height * 1.3)
                        .rotationEffect(.degrees(Double(i - 1) * 16 + (nefes ? 3 : -3)))
                        .position(x: g.size.width / 2 + CGFloat(i - 1) * w * 0.32, y: 0)
                        .blendMode(.plusLighter)
                }
                // Kaldırım gölgesi
                Ellipse()
                    .fill(.black.opacity(0.8))
                    .frame(width: w * 1.04, height: h * 0.14)
                    .blur(radius: h * 0.05)
                    .position(x: g.size.width / 2, y: merkezY + h * 0.48)
                DukkanGorseli(firma: firma, genislik: w)
                    .shadow(color: renk.opacity(0.4), radius: h * 0.12)
                    .scaleEffect(gir ? 1 : 1.07)
                    .opacity(gir ? 1 : 0)
                    .position(x: g.size.width / 2, y: merkezY)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .clipped()
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) { gir = true }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { nefes = true }
        }
    }
}

// MARK: - Harita altı paneller

/// Şubeye gidilirken: firma, kalan süre, vazgeç.
struct GidisPaneli: View {
    let gidis: Gidis
    @ObservedObject var oyun: OyunDeposu

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { ctx in
            let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
            let gecen = oyun.gecenDakika(gidis.baslangicAn, an)
            let kalan = max(0, gidis.rota.sureDk - gecen)
            let vardi = kalan <= 0

            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    RentacarCephesi(firma: gidis.sube.firma, boy: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vardi ? "Şubeye varıldı" : "Şubeye gidiliyor")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        Text(gidis.sube.firma.ad)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(gidis.sube.ilce)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 6) {
                    IlerlemeCubugu(oran: min(1, gecen / max(gidis.rota.sureDk, 0.01)),
                                   renk: Color(OyunKatmanlari.rentacarRengi))
                    HStack {
                        Text(vardi ? "Varıldı" : "\(Bicim.dakika(kalan)) kaldı")
                            .contentTransition(.numericText())
                        Spacer()
                        Text("Varış \(oyun.saat(oyun.oyunDakikasi(an) + kalan).saat)")
                    }
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                if !vardi {
                    KucukTus(baslik: "Vazgeç", simge: "xmark", acik: !oyun.isleniyor) {
                        Task { await oyun.gidisiBirak() }
                    }
                }
            }
            .padding(18)
            .cam(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
    }
}

/// Arabasızken: yolcu gelmez, kiralama uygulamasına yönlendirir.
struct ArabaYokHapi: View {
    let kirala: () -> Void
    @State private var salla = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "car.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("Araban yok")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Button(action: kirala) {
                Label("Kirala", systemImage: "key.fill")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Renkler.ana))
                    .scaleEffect(salla ? 1.06 : 1)
            }
            .buttonStyle(BasmaStili())
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .cam(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { salla = true }
        }
    }
}

// MARK: - Telefondaki Kiralama uygulaması

struct KiralamaUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let k: CGFloat
    let kapat: () -> Void
    @State private var subeler: [SubeOzeti]?
    @State private var hata: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14 * k) {
                    if let kiralama = oyun.durum?.kiralama {
                        AktifKiralamaKarti(kiralama: kiralama, oyun: oyun, k: k)
                    } else {
                        Label("Araban yok", systemImage: "car.fill")
                            .font(.system(size: 14 * k, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(oyun.durum?.filoListesi ?? []) { arac in
                        AktifKiralamaKarti(kiralama: arac, oyun: oyun, k: k)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }

                    Text("Yakındaki şubeler")
                        .font(.system(size: 20 * k, weight: .heavy, design: .rounded))
                        .padding(.top, 6 * k)

                    if let subeler {
                        ForEach(Array(subeler.enumerated()), id: \.element.id) { i, s in
                            SubeSatiri(sube: s, oyun: oyun, k: k) {
                                Task { if await oyun.subeyeGit(s.id) { kapat() } }
                            } kiralandi: {
                                kapat()
                            }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(i) * 0.04),
                                       value: subeler.count)
                        }
                    } else if let hata {
                        Text(hata).font(.system(size: 13 * k)).foregroundStyle(.secondary)
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 30 * k)
                    }
                }
                .padding(12 * k)
            }
            .scrollIndicators(.hidden)
            .background(Color.black)
            .navigationTitle("Kiralama")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
        .task {
            do {
                let liste = try await Sunucu.subeler()
                withAnimation { subeler = liste }
            } catch {
                hata = error.localizedDescription
            }
        }
    }
}

/// Şube: dükkân afişli büyük kart.
struct SubeSatiri: View {
    let sube: SubeOzeti
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    let git: () -> Void
    let kiralandi: () -> Void

    var body: some View {
        NavigationLink {
            SubeIlanEkrani(subeId: sube.id, oyun: oyun, kucuk: true, kiralandi: kiralandi)
        } label: {
            ZStack(alignment: .bottomLeading) {
                DukkanSahnesi(firma: sube.firma, ust: 8 * k, alt: 34 * k)
                LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2 * k) {
                        Text(sube.firma.ad)
                            .font(.system(size: 16 * k, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(sube.ilce) · \(sube.firma.buyuk ? "Zincir" : "Yerel") · \(Bicim.km(sube.mesafeM ?? 0))")
                            .font(.system(size: 11 * k, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if sube.firma.turler.contains("pay") {
                        Cip(metin: "Kazançtan pay", simge: "percent", s: k * 0.85, renk: .orange)
                    }
                }
                .padding(10 * k)
            }
            .frame(height: 150 * k)
            .clipShape(RoundedRectangle(cornerRadius: 18 * k, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18 * k, style: .continuous)
                .stroke(LinearGradient(colors: [sube.firma.renkDegeri.opacity(0.6), .white.opacity(0.05)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: sube.firma.renkDegeri.opacity(0.25), radius: 12, y: 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(BasmaStili())
        .overlay(alignment: .topTrailing) {
            if (sube.mesafeM ?? 0) > 80, oyun.durum?.kiralama != nil, oyun.durum?.gidis == nil {
                Button(action: git) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.system(size: 15 * k, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34 * k, height: 34 * k)
                        .background(Circle().fill(Color(OyunKatmanlari.rentacarRengi)))
                        .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                }
                .buttonStyle(BasmaStili())
                .padding(8 * k)
            }
        }
    }
}

/// Aktif kiralama: araba vitrinde, kalan süre, uzatma. Filodaki araba için şoför ya da boşta.
struct AktifKiralamaKarti: View {
    let kiralama: Kiralama
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var uzatGun = 1
    @State private var uzatAcik = false

    private var baslik: String {
        switch kiralama.kullanan {
        case "sofor": return "Şoför · \(kiralama.sofor?.ad ?? "")"
        case "bos": return "Boşta"
        default: return "Arabam"
        }
    }

    var body: some View {
        let firma = kiralama.sube.firma
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                AracVitrini(model: kiralama.model, renk: kiralama.renk, isik: firma.renkDegeri, doluluk: 0.7)
                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2 * k) {
                    Text(baslik.uppercased(with: Locale(identifier: "tr")))
                        .font(.system(size: 10 * k, weight: .heavy))
                        .tracking(1.2 * k)
                        .foregroundStyle(firma.renkDegeri.isikli)
                    Text("\(kiralama.model.ad) · \(String(kiralama.yil))")
                        .font(.system(size: 17 * k, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(firma.ad)
                        .font(.system(size: 11 * k, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(12 * k)
            }
            .frame(height: 150 * k)
            .overlay(alignment: .topTrailing) {
                if let s = kiralama.sofor {
                    YuzResmi(adres: s.yuz, ad: s.ad, boyut: 40 * k)
                        .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
                        .padding(10 * k)
                }
            }

            VStack(alignment: .leading, spacing: 10 * k) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
                    let kalan = oyun.gecenDakika(an, kiralama.bitis)
                    HStack {
                        Image(systemName: "clock.fill")
                        Text("\(Bicim.sure(kalan)) kaldı")
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Spacer()
                        if kiralama.payli {
                            Text(verbatim: "Firma payı %\(Int((kiralama.payOrani * 100).rounded()))")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.system(size: 12.5 * k, weight: .semibold))
                    .foregroundStyle(kalan < 120 ? Renkler.varis : .secondary)
                }

                if uzatAcik {
                    let tutar = kiralama.uzatmaTutari(uzatGun)
                    let yeter = tutar <= (oyun.durum?.paraKurus ?? 0)
                    GunSecici(gun: $uzatGun, enCok: max(1, kiralama.enCokUzatma),
                              indirim: kiralama.payli ? 0 : Indirim.oran(uzatGun, kiralama.indirimler), kucuk: true)
                    Button {
                        Task {
                            if await oyun.uzat(gun: uzatGun, kiralamaId: kiralama.kullanan == nil ? nil : kiralama.id) {
                                withAnimation(.spring) { uzatAcik = false }
                            }
                        }
                    } label: {
                        Text(kiralama.payli ? "\(uzatGun) gün uzat" : "\(uzatGun) gün uzat · \(Bicim.para(tutar))")
                            .font(.system(size: 14 * k, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40 * k)
                            .background(Capsule().fill(Renkler.ana))
                    }
                    .buttonStyle(BasmaStili())
                    .disabled(!yeter || oyun.isleniyor || kiralama.enCokUzatma < 1)
                    .opacity(yeter ? 1 : 0.5)
                } else if kiralama.enCokUzatma > 0 {
                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { uzatAcik = true }
                    } label: {
                        Label("Uzat", systemImage: "calendar.badge.plus")
                            .font(.system(size: 13 * k, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36 * k)
                            .background(Capsule().fill(.white.opacity(0.12)))
                    }
                    .buttonStyle(BasmaStili())
                }

                if kiralama.bosta {
                    HStack(spacing: 8 * k) {
                        KartTusu(baslik: "Ben süreyim", simge: "steeringwheel", vurgu: true,
                                 acik: oyun.arabaDegisebilir && !oyun.isleniyor, k: k) {
                            Task { await oyun.arabayaGec(kiralama.id) }
                        }
                        if let bekleyenler = oyun.durum?.bekleyenSoforler, !bekleyenler.isEmpty {
                            Menu {
                                ForEach(bekleyenler) { s in
                                    Button(s.ad) { Task { await oyun.soforAta(s.id, kiralamaId: kiralama.id) } }
                                }
                            } label: {
                                KartTusuEtiketi(baslik: "Şoför ata", simge: "person.badge.plus", k: k)
                            }
                        }
                    }
                }
            }
            .padding(12 * k)
        }
        .background(Color(white: 0.09))
        .clipShape(RoundedRectangle(cornerRadius: 20 * k, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20 * k, style: .continuous)
            .stroke(LinearGradient(colors: [firma.renkDegeri.opacity(0.6), .white.opacity(0.05)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}
