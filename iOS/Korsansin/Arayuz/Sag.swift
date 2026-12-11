import SwiftUI

// ŞAG uygulaması (oyun içi çağırma uygulaması, gerçek Martı TAG gibi: komisyon yok, paket alınır).
// Üç hâl: başvuru (ad soyad, araç, belgeler) → inceleme (1 oyun günü) → sürücü ekranı
// (Müsait/Meşgul, paketler, bugünün kazancı, puan, belgeler). Renk Martı yeşili.

enum SagRenk {
    static let yesil = Color(red: 0.0, green: 0.80, blue: 0.42)
    static let koyu = Color(red: 0.0, green: 0.42, blue: 0.24)
    static let acik = Color(red: 0.55, green: 1.0, blue: 0.72)
}

struct SagUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    /// Büyütülen belge (ekranın içinde açılır, telefonun dışına taşmaz).
    @State private var acikBelge: BelgeTuru?
    @Namespace private var belgeAlani

    var body: some View {
        let sag = oyun.durum?.sag
        ZStack {
            SagZemin(aktif: sag?.aktif == true)

            Group {
                switch sag?.durum ?? "" {
                case "onayli":
                    SagSurucuEkrani(oyun: oyun, sag: sag!, k: k, belgeAc: belgeAc, alan: belgeAlani, acikBelge: acikBelge)
                        .transition(.asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity), removal: .opacity))
                case "inceleniyor":
                    SagIncelemeEkrani(oyun: oyun, sag: sag!, k: k, belgeAc: belgeAc, alan: belgeAlani, acikBelge: acikBelge)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                case "":
                    ProgressView().tint(.white)
                default:
                    SagBasvuruEkrani(oyun: oyun, sag: sag!, k: k)
                        .transition(.opacity)
                }
            }

            if let tur = acikBelge, let b = sag?.belgeler {
                Color.black.opacity(0.75)
                    .ignoresSafeArea()
                    .onTapGesture { belgeAc(nil) }
                    .transition(.opacity)
                BelgeGorunumu(tur: tur, belgeler: b)
                    .matchedGeometryEffect(id: tur, in: belgeAlani)
                    .padding(.horizontal, 16 * k)
                    .onTapGesture { belgeAc(nil) }
                    .zIndex(2)
            }
        }
        .animation(.spring(response: 0.55, dampingFraction: 0.86), value: sag?.durum)
        .environment(\.colorScheme, .dark)
    }

    private func belgeAc(_ tur: BelgeTuru?) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { acikBelge = tur }
    }
}

// MARK: - Ortak parçalar

/// Koyu zemin, üstte yavaşça dolaşan yeşil ışık; müsaitken daha parlak.
struct SagZemin: View {
    let aktif: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    Color(red: 0.02, green: 0.05, blue: 0.04)
                    Circle()
                        .fill(SagRenk.yesil.opacity(aktif ? 0.45 : 0.22))
                        .frame(width: g.size.width * 1.1)
                        .blur(radius: g.size.width * 0.25)
                        .offset(x: sin(t / 4) * g.size.width * 0.2, y: -g.size.height * 0.42 + cos(t / 5) * 20)
                    Circle()
                        .fill(Color(red: 0.0, green: 0.6, blue: 0.7).opacity(0.18))
                        .frame(width: g.size.width * 0.9)
                        .blur(radius: g.size.width * 0.25)
                        .offset(x: cos(t / 6) * g.size.width * 0.25, y: g.size.height * 0.45)
                }
                .animation(.easeInOut(duration: 0.8), value: aktif)
            }
        }
        .ignoresSafeArea()
    }
}

/// ŞAG logosu: yeşil yuvarlak kare, beyaz yazı.
struct SagLogo: View {
    var boy: CGFloat = 64
    var body: some View {
        RoundedRectangle(cornerRadius: boy * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [SagRenk.yesil, SagRenk.koyu], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: boy, height: boy)
            .overlay {
                Text("ŞAG")
                    .font(.system(size: boy * 0.32, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .overlay(RoundedRectangle(cornerRadius: boy * 0.28, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 0.8))
            .shadow(color: SagRenk.yesil.opacity(0.5), radius: boy * 0.25, y: boy * 0.08)
    }
}

/// Bölüm başlığı (küçük, büyük harf).
private struct Bolum: View {
    let metin: String
    let k: CGFloat
    var body: some View {
        Text(metin)
            .font(.system(size: 12 * k, weight: .bold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4 * k)
    }
}

private extension View {
    /// ŞAG kartı: koyu cam yüzey.
    func sagKarti(_ k: CGFloat, vurgu: Bool = false) -> some View {
        self
            .padding(14 * k)
            .background(RoundedRectangle(cornerRadius: 24 * k, style: .continuous).fill(Color.white.opacity(0.06)))
            .background(RoundedRectangle(cornerRadius: 24 * k, style: .continuous).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 24 * k, style: .continuous)
                .stroke(LinearGradient(colors: [(vurgu ? SagRenk.yesil : Color.white).opacity(vurgu ? 0.7 : 0.18),
                                                .white.opacity(0.03)],
                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }

    /// Açılışta sırayla yaylanarak belirme.
    func sagBelir(_ sira: Int) -> some View { modifier(SagBelir(sira: sira)) }
}

private struct SagBelir: ViewModifier {
    let sira: Int
    @State private var goster = false
    func body(content: Content) -> some View {
        content
            .opacity(goster ? 1 : 0)
            .offset(y: goster ? 0 : 24)
            .blur(radius: goster ? 0 : 6)
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.05 + Double(sira) * 0.06)) { goster = true }
            }
    }
}

/// Oyun saatinde kalan süre.
@MainActor
private func kalanOyunDakikasi(_ an: Date?, _ oyun: OyunDeposu) -> Double {
    guard let an else { return 0 }
    return max(0, an.timeIntervalSince(oyun.sunucuSimdi)) * (oyun.durum?.zaman.hiz ?? 60) / 60
}

/// Büyük yeşil ana tuş.
private struct SagTusu: View {
    let baslik: String
    var simge: String? = nil
    let acik: Bool
    let k: CGFloat
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 8 * k) {
                if let simge { Image(systemName: simge) }
                Text(baslik)
            }
            .font(.system(size: 17 * k, weight: .heavy, design: .rounded))
            .foregroundStyle(acik ? Color.white : Color.white.opacity(0.4))
            .frame(maxWidth: .infinity)
            .frame(height: 54 * k)
            .renkliCam(Capsule(), renk: acik ? SagRenk.yesil : Color.white.opacity(0.12))
        }
        .buttonStyle(BasmaStili())
        .disabled(!acik)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: acik)
    }
}

/// Belgeler: yan yana küçük belgeler; dokununca büyür.
private struct BelgeSeridi: View {
    let belgeler: SagBelgeleri
    let k: CGFloat
    let belgeAc: (BelgeTuru?) -> Void
    let alan: Namespace.ID
    let acikBelge: BelgeTuru?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14 * k) {
                ForEach(BelgeTuru.allCases) { tur in
                    VStack(alignment: .leading, spacing: 8 * k) {
                        Group {
                            if acikBelge == tur {
                                Color.clear
                            } else {
                                BelgeGorunumu(tur: tur, belgeler: belgeler)
                                    .matchedGeometryEffect(id: tur, in: alan)
                            }
                        }
                        .frame(height: 130 * k)
                        .frame(width: 130 * k * tur.oran)
                        Label(tur.ad, systemImage: "checkmark.seal.fill")
                            .font(.system(size: 11.5 * k, weight: .semibold))
                            .foregroundStyle(SagRenk.acik)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { belgeAc(tur) }
                    .scrollTransition { icerik, faz in
                        icerik.scaleEffect(faz.isIdentity ? 1 : 0.9).opacity(faz.isIdentity ? 1 : 0.6)
                    }
                }
            }
            .padding(.horizontal, 2 * k)
            .padding(.vertical, 10 * k)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Başvuru

struct SagBasvuruEkrani: View {
    @ObservedObject var oyun: OyunDeposu
    let sag: SagDurumu
    let k: CGFloat
    @State private var adSoyad = ""
    @State private var secilen: String?
    @State private var eklenen: Set<BelgeTuru> = []
    @State private var taranan: BelgeTuru?
    @State private var gonderildi = 0
    @FocusState private var odak: Bool

    private var arabalar: [Kiralama] {
        guard let d = oyun.durum else { return [] }
        return ([d.kiralama].compactMap { $0 } + d.filoListesi)
    }

    private var adGecerli: Bool {
        let a = adSoyad.trimmingCharacters(in: .whitespaces)
        return a.count >= 5 && a.count <= 40 && a.contains(" ")
    }

    private var hazir: Bool { adGecerli && secilen != nil && eklenen.count == BelgeTuru.allCases.count }

    var body: some View {
        ScrollView {
            VStack(spacing: 18 * k) {
                VStack(spacing: 12 * k) {
                    SagLogo(boy: 74 * k)
                        .phaseAnimator([0, 1]) { v, faz in
                            v.scaleEffect(faz == 1 ? 1.04 : 1).rotationEffect(.degrees(faz == 1 ? 2 : -2))
                        } animation: { _ in .easeInOut(duration: 1.8) }
                    Text("Sürücü başvurusu")
                        .font(.system(size: 24 * k, weight: .black, design: .rounded))
                    AdimCubugu(adim: adim, k: k)
                }
                .padding(.top, 8 * k)
                .sagBelir(0)

                VStack(spacing: 8 * k) {
                    Bolum(metin: "Ad soyad", k: k)
                    HStack(spacing: 10 * k) {
                        Image(systemName: "person.fill").foregroundStyle(SagRenk.yesil)
                        TextField("Ad Soyad", text: $adSoyad)
                            .textContentType(.name)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .focused($odak)
                            .submitLabel(.done)
                        if adGecerli {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(SagRenk.yesil)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .font(.system(size: 16 * k, weight: .semibold))
                    .padding(.horizontal, 16 * k)
                    .frame(height: 52 * k)
                    .cam(RoundedRectangle(cornerRadius: 18 * k, style: .continuous))
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: adGecerli)
                }
                .sagBelir(1)

                VStack(spacing: 8 * k) {
                    Bolum(metin: "Araç", k: k)
                    if arabalar.isEmpty {
                        Label("Araç yok", systemImage: "car.side")
                            .font(.system(size: 14 * k, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .sagKarti(k)
                    }
                    ForEach(arabalar) { a in
                        AracSecimi(arac: a, enEski: sag.enEskiModelYili, secili: secilen == a.id, k: k) {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { secilen = a.id }
                        }
                    }
                }
                .sagBelir(2)

                VStack(spacing: 8 * k) {
                    Bolum(metin: "Belgeler", k: k)
                    VStack(spacing: 0) {
                        ForEach(Array(BelgeTuru.allCases.enumerated()), id: \.element) { i, tur in
                            BelgeEkleSatiri(tur: tur, eklendi: eklenen.contains(tur), taraniyor: taranan == tur, k: k) {
                                ekle(tur)
                            }
                            if i < BelgeTuru.allCases.count - 1 { Divider().opacity(0.25).padding(.leading, 52 * k) }
                        }
                    }
                    .sagKarti(k)
                }
                .sagBelir(3)

                SagTusu(baslik: "Başvur", simge: "paperplane.fill", acik: hazir && !oyun.isleniyor, k: k) {
                    guard let secilen else { return }
                    odak = false
                    Task {
                        if await oyun.sagBasvur(adSoyad: adSoyad.trimmingCharacters(in: .whitespaces), kiralamaId: secilen) {
                            gonderildi += 1
                        }
                    }
                }
                .sagBelir(4)
                .padding(.bottom, 10 * k)
            }
            .padding(.horizontal, 16 * k)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .sensoryFeedback(.success, trigger: gonderildi)
        .sensoryFeedback(.selection, trigger: secilen)
        .onAppear { if adSoyad.isEmpty, let a = sag.adSoyad { adSoyad = a } }
    }

    private var adim: Int {
        if !adGecerli { return 0 }
        if secilen == nil { return 1 }
        return eklenen.count == BelgeTuru.allCases.count ? 3 : 2
    }

    /// Belge "taranır": kısa bir tarama animasyonundan sonra eklenir.
    private func ekle(_ tur: BelgeTuru) {
        guard taranan == nil, !eklenen.contains(tur) else { return }
        withAnimation(.easeInOut(duration: 0.2)) { taranan = tur }
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                taranan = nil
                eklenen.insert(tur)
            }
        }
    }
}

/// Üç adım: bilgiler, araç, belgeler.
private struct AdimCubugu: View {
    let adim: Int
    let k: CGFloat
    var body: some View {
        HStack(spacing: 6 * k) {
            ForEach(0..<3) { i in
                Capsule()
                    .fill(i < adim ? AnyShapeStyle(SagRenk.yesil.gradient) : AnyShapeStyle(Color.white.opacity(0.14)))
                    .frame(width: i < adim ? 46 * k : 30 * k, height: 6 * k)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: adim)
    }
}

private struct AracSecimi: View {
    let arac: Kiralama
    let enEski: Int
    let secili: Bool
    let k: CGFloat
    let sec: () -> Void

    var body: some View {
        let uygun = arac.yil >= enEski
        Button(action: sec) {
            HStack(spacing: 12 * k) {
                ZStack {
                    Circle().fill(secili ? SagRenk.yesil : Color.white.opacity(0.08))
                    Image(systemName: secili ? "checkmark" : "car.fill")
                        .font(.system(size: 15 * k, weight: .bold))
                        .foregroundStyle(secili ? Color.black : Color.white.opacity(0.7))
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 40 * k, height: 40 * k)
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text(arac.model.ad)
                        .font(.system(size: 15 * k, weight: .bold))
                        .lineLimit(1)
                    HStack(spacing: 6 * k) {
                        if let p = arac.plaka { PlakaGorunumu(plaka: p, boy: 0.75 * k) }
                        Text(String(arac.yil))
                            .font(.system(size: 12 * k, weight: .semibold).monospacedDigit())
                            .foregroundStyle(uygun ? Color.secondary : Renkler.varis)
                    }
                }
                Spacer(minLength: 0)
                if !uygun {
                    Text("\(String(enEski)) öncesi")
                        .font(.system(size: 11 * k, weight: .bold))
                        .foregroundStyle(Renkler.varis)
                }
            }
            .foregroundStyle(.primary)
            .sagKarti(k, vurgu: secili)
            .scaleEffect(secili ? 1.015 : 1)
        }
        .buttonStyle(BasmaStili())
        .disabled(!uygun)
        .opacity(uygun ? 1 : 0.5)
    }
}

private struct BelgeEkleSatiri: View {
    let tur: BelgeTuru
    let eklendi: Bool
    let taraniyor: Bool
    let k: CGFloat
    let ekle: () -> Void

    var body: some View {
        HStack(spacing: 12 * k) {
            ZStack {
                RoundedRectangle(cornerRadius: 10 * k, style: .continuous)
                    .fill(eklendi ? SagRenk.yesil.opacity(0.2) : Color.white.opacity(0.07))
                Image(systemName: tur.simge)
                    .font(.system(size: 16 * k, weight: .semibold))
                    .foregroundStyle(eklendi ? SagRenk.yesil : Color.white.opacity(0.8))
                // Tarama çizgisi
                if taraniyor {
                    TaramaCizgisi().clipShape(RoundedRectangle(cornerRadius: 10 * k, style: .continuous))
                }
            }
            .frame(width: 40 * k, height: 40 * k)

            Text(tur.ad).font(.system(size: 15 * k, weight: .semibold))
            Spacer(minLength: 0)

            if eklendi {
                Label("Eklendi", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13 * k, weight: .bold))
                    .foregroundStyle(SagRenk.yesil)
                    .transition(.scale.combined(with: .opacity))
            } else if taraniyor {
                ProgressView().tint(SagRenk.yesil)
            } else {
                Button(action: ekle) {
                    Label("Ekle", systemImage: "camera.viewfinder")
                        .font(.system(size: 13 * k, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12 * k)
                        .frame(height: 32 * k)
                        .background(Capsule().fill(SagRenk.yesil))
                }
                .buttonStyle(BasmaStili())
            }
        }
        .padding(.vertical, 8 * k)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: eklendi)
        .animation(.easeInOut(duration: 0.2), value: taraniyor)
        .sensoryFeedback(.success, trigger: eklendi)
    }
}

private struct TaramaCizgisi: View {
    @State private var asagi = false
    var body: some View {
        GeometryReader { g in
            LinearGradient(colors: [.clear, SagRenk.acik.opacity(0.9), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: g.size.height * 0.35)
                .offset(y: asagi ? g.size.height * 0.8 : -g.size.height * 0.2)
                .onAppear {
                    withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { asagi = true }
                }
        }
    }
}

// MARK: - İnceleme

struct SagIncelemeEkrani: View {
    @ObservedObject var oyun: OyunDeposu
    let sag: SagDurumu
    let k: CGFloat
    let belgeAc: (BelgeTuru?) -> Void
    let alan: Namespace.ID
    let acikBelge: BelgeTuru?

    var body: some View {
        ScrollView {
            VStack(spacing: 18 * k) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let kalan = kalanOyunDakikasi(sag.onayAn, oyun)
                    let toplam = max(1, (sag.onayAn ?? .now).timeIntervalSince(sag.basvuruAn ?? .now)
                        * (oyun.durum?.zaman.hiz ?? 60) / 60)
                    let oran = min(1, max(0, 1 - kalan / toplam))
                    VStack(spacing: 14 * k) {
                        ZStack {
                            Circle().stroke(Color.white.opacity(0.08), lineWidth: 10 * k)
                            Circle()
                                .trim(from: 0, to: oran)
                                .stroke(AngularGradient(colors: [SagRenk.koyu, SagRenk.yesil, SagRenk.acik], center: .center),
                                        style: StrokeStyle(lineWidth: 10 * k, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(.easeInOut(duration: 0.8), value: oran)
                            VStack(spacing: 4 * k) {
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.system(size: 30 * k, weight: .semibold))
                                    .foregroundStyle(SagRenk.yesil)
                                    .symbolEffect(.pulse, options: .repeating)
                                Text(Bicim.sure(kalan))
                                    .font(.system(size: 20 * k, weight: .black, design: .rounded).monospacedDigit())
                                    .contentTransition(.numericText())
                            }
                        }
                        .frame(width: 170 * k, height: 170 * k)
                        Text("Başvurun inceleniyor")
                            .font(.system(size: 22 * k, weight: .black, design: .rounded))
                    }
                }
                .padding(.top, 14 * k)
                .sagBelir(0)

                VStack(alignment: .leading, spacing: 0) {
                    ZamanCizelgesiSatiri(baslik: "Başvuru alındı", alt: sag.plaka, durum: .bitti, son: false, k: k)
                    ZamanCizelgesiSatiri(baslik: "Belgeler inceleniyor", alt: nil, durum: .suruyor, son: false, k: k)
                    ZamanCizelgesiSatiri(baslik: "Hesap onayı", alt: nil, durum: .bekliyor, son: true, k: k)
                }
                .sagKarti(k)
                .sagBelir(1)

                if let b = sag.belgeler {
                    VStack(spacing: 4 * k) {
                        Bolum(metin: "Belgelerim", k: k)
                        BelgeSeridi(belgeler: b, k: k, belgeAc: belgeAc, alan: alan, acikBelge: acikBelge)
                    }
                    .sagBelir(2)
                }
            }
            .padding(.horizontal, 16 * k)
            .padding(.bottom, 12 * k)
        }
        .scrollIndicators(.hidden)
    }
}

private struct ZamanCizelgesiSatiri: View {
    enum Durum { case bitti, suruyor, bekliyor }
    let baslik: String
    let alt: String?
    let durum: Durum
    let son: Bool
    let k: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 12 * k) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(durum == .bekliyor ? Color.white.opacity(0.12) : SagRenk.yesil)
                    switch durum {
                    case .bitti: Image(systemName: "checkmark").font(.system(size: 11 * k, weight: .black)).foregroundStyle(.black)
                    case .suruyor: ProgressView().controlSize(.mini).tint(.black)
                    case .bekliyor: EmptyView()
                    }
                }
                .frame(width: 24 * k, height: 24 * k)
                if !son {
                    Rectangle()
                        .fill(durum == .bitti ? SagRenk.yesil : Color.white.opacity(0.12))
                        .frame(width: 2 * k, height: 26 * k)
                }
            }
            VStack(alignment: .leading, spacing: 2 * k) {
                Text(baslik)
                    .font(.system(size: 15 * k, weight: durum == .bekliyor ? .medium : .bold))
                    .foregroundStyle(durum == .bekliyor ? Color.secondary : Color.primary)
                if let alt { Text(alt).font(.system(size: 12 * k, design: .monospaced)).foregroundStyle(.secondary) }
            }
            .padding(.top, 2 * k)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Sürücü ekranı

struct SagSurucuEkrani: View {
    @ObservedObject var oyun: OyunDeposu
    let sag: SagDurumu
    let k: CGFloat
    let belgeAc: (BelgeTuru?) -> Void
    let alan: Namespace.ID
    let acikBelge: BelgeTuru?
    @State private var alinacak: SagDurumu.Paket?
    @State private var alindi = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 16 * k) {
                HStack(alignment: .center, spacing: 12 * k) {
                    SagLogo(boy: 44 * k)
                    VStack(alignment: .leading, spacing: 2 * k) {
                        Text(sag.adSoyad ?? "")
                            .font(.system(size: 18 * k, weight: .black, design: .rounded))
                            .lineLimit(1)
                        if let p = sag.plaka { PlakaGorunumu(plaka: p, boy: 0.72 * k) }
                    }
                    Spacer(minLength: 0)
                    PuanRozeti(puan: sag.puan ?? 5, sayi: sag.puanSayisi ?? 0, k: k)
                }
                .sagBelir(0)

                MusaitAnahtari(oyun: oyun, sag: sag, k: k)
                    .sagBelir(1)

                if let y = oyun.durum?.yolculuk, y.sagdan {
                    SagYolculukKarti(y: y, oyun: oyun, k: k)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                HStack(spacing: 12 * k) {
                    Istatistik(baslik: "Bugün", deger: Bicim.para(sag.bugun?.kazancKurus ?? 0),
                               sayi: Double(sag.bugun?.kazancKurus ?? 0), simge: "turkishlirasign.circle.fill",
                               renk: SagRenk.yesil, k: k)
                    Istatistik(baslik: "Yolculuk", deger: "\(sag.bugun?.yolculuk ?? 0)",
                               sayi: Double(sag.bugun?.yolculuk ?? 0), simge: "figure.wave", renk: .cyan, k: k)
                }
                .sagBelir(2)

                VStack(spacing: 8 * k) {
                    Bolum(metin: "Paketler", k: k)
                    if sag.paketVar { AktifPaket(oyun: oyun, sag: sag, k: k) }
                    HStack(spacing: 10 * k) {
                        ForEach(sag.paketler) { p in
                            PaketKarti(paket: p, k: k, en: p.id == "haftalik") { alinacak = p }
                        }
                    }
                }
                .sagBelir(3)

                if let b = sag.belgeler {
                    VStack(spacing: 4 * k) {
                        Bolum(metin: "Belgelerim", k: k)
                        BelgeSeridi(belgeler: b, k: k, belgeAc: belgeAc, alan: alan, acikBelge: acikBelge)
                    }
                    .sagBelir(4)
                }
            }
            .padding(.horizontal, 16 * k)
            .padding(.bottom, 14 * k)
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: oyun.durum?.yolculuk?.id)
        }
        .scrollIndicators(.hidden)
        .confirmationDialog(alinacak.map { "\($0.ad) paket · \(Bicim.para($0.kurus))" } ?? "",
                            isPresented: Binding(get: { alinacak != nil }, set: { if !$0 { alinacak = nil } }),
                            titleVisibility: .visible) {
            Button("Satın al") {
                guard let p = alinacak else { return }
                Task { if await oyun.sagPaketAl(p.id) { alindi += 1 } }
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .sensoryFeedback(.success, trigger: alindi)
    }
}

/// Büyük Müsait / Meşgul anahtarı; müsaitken etrafında radar dalgaları.
private struct MusaitAnahtari: View {
    @ObservedObject var oyun: OyunDeposu
    let sag: SagDurumu
    let k: CGFloat
    @State private var dokunus = 0

    var body: some View {
        let musait = sag.musait == true
        let aktif = sag.aktif == true
        let acilabilir = sag.paketVar || musait
        VStack(spacing: 14 * k) {
            Button {
                dokunus += 1
                Task { _ = await oyun.sagMusait(!musait) }
            } label: {
                ZStack {
                    if aktif { RadarDalgalari(k: k) }
                    Circle()
                        .fill(musait
                              ? AnyShapeStyle(LinearGradient(colors: [SagRenk.acik, SagRenk.yesil, SagRenk.koyu],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                              : AnyShapeStyle(Color.white.opacity(0.08)))
                        .frame(width: 128 * k, height: 128 * k)
                        .overlay(Circle().stroke(.white.opacity(musait ? 0.5 : 0.15), lineWidth: 1))
                        .shadow(color: musait ? SagRenk.yesil.opacity(0.7) : .clear, radius: 26 * k)
                    VStack(spacing: 4 * k) {
                        Image(systemName: "power")
                            .font(.system(size: 34 * k, weight: .bold))
                            .symbolEffect(.bounce, value: dokunus)
                        Text(musait ? "Müsait" : "Meşgul")
                            .font(.system(size: 16 * k, weight: .heavy, design: .rounded))
                            .contentTransition(.interpolate)
                    }
                    .foregroundStyle(musait ? Color.black : Color.white)
                }
                .frame(width: 190 * k, height: 190 * k)
            }
            .buttonStyle(BasmaStili())
            .disabled(!acilabilir || oyun.isleniyor)
            .opacity(acilabilir ? 1 : 0.45)
            .sensoryFeedback(.impact(weight: .heavy), trigger: dokunus)

            // İşlevsel durum: neden yolcu gelmediği.
            Group {
                if !sag.paketVar {
                    Label("Paket yok", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
                } else if sag.kayitliArabada == false {
                    Label("Kayıtlı araçta değilsin · \(sag.plaka ?? "")", systemImage: "car.side")
                        .foregroundStyle(.orange)
                } else if aktif {
                    Label("Yolcu aranıyor", systemImage: "dot.radiowaves.left.and.right").foregroundStyle(SagRenk.acik)
                }
            }
            .font(.system(size: 13 * k, weight: .bold))
            .transition(.opacity)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6 * k)
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: musait)
        .animation(.easeInOut(duration: 0.3), value: aktif)
    }
}

private struct RadarDalgalari: View {
    let k: CGFloat
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3) { i in
                    let faz = (t / 2.4 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .stroke(SagRenk.yesil.opacity(0.55 * (1 - faz)), lineWidth: 2 * k)
                        .frame(width: 128 * k, height: 128 * k)
                        .scaleEffect(1 + faz * 0.5)
                }
            }
        }
    }
}

private struct PuanRozeti: View {
    let puan: Double
    let sayi: Int
    let k: CGFloat
    var body: some View {
        VStack(alignment: .trailing, spacing: 2 * k) {
            HStack(spacing: 4 * k) {
                Image(systemName: "star.fill").foregroundStyle(.yellow)
                Text(String(format: "%.2f", puan).replacingOccurrences(of: ".", with: ","))
                    .contentTransition(.numericText(value: puan))
            }
            .font(.system(size: 17 * k, weight: .black, design: .rounded).monospacedDigit())
            Text("\(sayi) puan")
                .font(.system(size: 10.5 * k, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12 * k)
        .padding(.vertical, 8 * k)
        .cam(RoundedRectangle(cornerRadius: 16 * k, style: .continuous))
    }
}

private struct Istatistik: View {
    let baslik: String
    let deger: String
    let sayi: Double
    let simge: String
    let renk: Color
    let k: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: 8 * k) {
            Image(systemName: simge)
                .font(.system(size: 20 * k, weight: .semibold))
                .foregroundStyle(renk)
            Text(deger)
                .font(.system(size: 22 * k, weight: .black, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: sayi))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(baslik)
                .font(.system(size: 12 * k, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sagKarti(k)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: sayi)
    }
}

/// Süren paket: kalan süre ve azalan halka.
private struct AktifPaket: View {
    @ObservedObject var oyun: OyunDeposu
    let sag: SagDurumu
    let k: CGFloat
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let kalan = kalanOyunDakikasi(sag.paketBitis, oyun)
            let toplam = Double(sag.paketler.first { $0.id == sag.paketTuru }?.dk ?? 1440)
            let oran = min(1, kalan / max(toplam, 1))
            HStack(spacing: 14 * k) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 6 * k)
                    Circle()
                        .trim(from: 0, to: oran)
                        .stroke(SagRenk.yesil, style: StrokeStyle(lineWidth: 6 * k, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.8), value: oran)
                    Image(systemName: "bolt.fill").font(.system(size: 15 * k, weight: .bold)).foregroundStyle(SagRenk.yesil)
                }
                .frame(width: 46 * k, height: 46 * k)
                VStack(alignment: .leading, spacing: 2 * k) {
                    Text(sag.paketler.first { $0.id == sag.paketTuru }?.ad ?? "Paket")
                        .font(.system(size: 15 * k, weight: .heavy))
                    Text("\(Bicim.sure(kalan)) kaldı")
                        .font(.system(size: 13 * k, weight: .semibold).monospacedDigit())
                        .foregroundStyle(kalan < 60 ? Color.orange : Color.secondary)
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 0)
            }
            .sagKarti(k, vurgu: true)
        }
    }
}

private struct PaketKarti: View {
    let paket: SagDurumu.Paket
    let k: CGFloat
    let en: Bool
    let sec: () -> Void
    var body: some View {
        Button(action: sec) {
            VStack(spacing: 6 * k) {
                Text(paket.ad)
                    .font(.system(size: 13 * k, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(Bicim.para(paket.kurus))
                    .font(.system(size: 17 * k, weight: .black, design: .rounded))
                    .foregroundStyle(SagRenk.yesil)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(paket.dk % 1440 == 0 ? "\(paket.dk / 1440) gün" : "\(paket.dk / 60) saat")
                    .font(.system(size: 10.5 * k, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6 * k)
            .sagKarti(k, vurgu: en)
            .overlay(alignment: .top) {
                if en {
                    Text("Avantajlı")
                        .font(.system(size: 9.5 * k, weight: .heavy))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 7 * k)
                        .padding(.vertical, 2.5 * k)
                        .background(Capsule().fill(SagRenk.yesil))
                        .offset(y: -8 * k)
                }
            }
        }
        .buttonStyle(BasmaStili())
    }
}

/// ŞAG'dan gelen süren teklif ya da yolculuk.
private struct SagYolculukKarti: View {
    let y: Yolculuk
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    var body: some View {
        let baslik: String = switch y.durum {
        case "teklif": "Yeni yolcu"
        case "yolcuya_gidiliyor": "Yolcuya gidiliyor"
        default: "Yolcuyla gidiliyor"
        }
        VStack(alignment: .leading, spacing: 10 * k) {
            HStack {
                Label(baslik, systemImage: "location.fill")
                    .font(.system(size: 13 * k, weight: .heavy))
                    .foregroundStyle(SagRenk.acik)
                Spacer()
                Text(Bicim.para(y.ucretKurus))
                    .font(.system(size: 18 * k, weight: .black, design: .rounded))
                    .foregroundStyle(SagRenk.yesil)
            }
            Text(y.yolcuAdi).font(.system(size: 16 * k, weight: .bold))
            HStack(spacing: 6 * k) {
                Circle().fill(Renkler.alis).frame(width: 7 * k, height: 7 * k)
                Text(y.alis.ad).lineLimit(1)
                Image(systemName: "arrow.right").font(.system(size: 10 * k, weight: .bold))
                Circle().fill(Renkler.varis).frame(width: 7 * k, height: 7 * k)
                Text(y.varis.ad).lineLimit(1)
            }
            .font(.system(size: 12.5 * k))
            .foregroundStyle(.secondary)
        }
        .sagKarti(k, vurgu: true)
    }
}
