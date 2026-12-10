import SwiftUI

// Oyun içi telefon. Sol üstteki düğmeyle alttan kayarak açılır; arkadaki harita kararır.
// Boş yere dokununca ya da telefonu aşağı çekince kapanır.
// Çerçeve Gemini ile üretilen şeffaf görsel (`telefon`); ekranın içi kodla çizilir ve
// görseldeki siyah ekran alanına oturtulur.

/// Görseldeki ölçüler (1408 × 2879 piksel), görsel boyutuna oranla.
enum TelefonOlcu {
    static let oran: CGFloat = 1408.0 / 2879.0  // genişlik / yükseklik

    // Ekran: siyah alanın içinde ince bir kenar payı bırakılır (gerçek telefondaki siyah çerçeve).
    static let sol: CGFloat = 92.0 / 1408
    static let sag: CGFloat = 101.0 / 1408
    static let ust: CGFloat = 106.0 / 2879
    static let alt: CGFloat = 97.0 / 2879
    static let kose: CGFloat = 201.0 / 1408

    // Kamera adası: ekranın içi çizilince görseldeki ada örtülür, aynı yere yeniden çizilir.
    static let hap = CGRect(x: 538.0 / 1408, y: 184.0 / 2879, width: 190.0 / 1408, height: 66.0 / 2879)
    static let kamera = CGRect(x: 807.0 / 1408, y: 184.0 / 2879, width: 66.0 / 1408, height: 66.0 / 2879)
}

// MARK: - Düğme

struct TelefonDugmesi: View {
    @Binding var acik: Bool

    var body: some View {
        Button { acik = true } label: {
            Image(systemName: "smartphone")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 54, height: 54)
                .cam(Circle(), etkilesimli: true)
        }
        .buttonStyle(BasmaStili())
        .sensoryFeedback(.impact(weight: .light), trigger: acik)
    }
}

// MARK: - Açılan katman

struct TelefonKatmani: View {
    @Binding var acik: Bool
    @Binding var uygulama: String?  // açık uygulama; nil = ana ekran
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    @State private var cekme: CGFloat = 0

    var body: some View {
        ZStack {
            if acik {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { kapat() }
                    .transition(.opacity)

                GeometryReader { geo in
                    let genislik = min(geo.size.width * 0.84, geo.size.height * 0.92 * TelefonOlcu.oran)
                    Telefon(oyun: oyun, harita: harita, uygulama: $uygulama, genislik: genislik, kapat: kapat)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .offset(y: max(0, cekme))
                // Uygulama açıkken aşağı çekme kapatmaz (uygulamanın kaydırmasıyla çakışmasın).
                .gesture(
                    DragGesture()
                        .onChanged { cekme = $0.translation.height }
                        .onEnded { d in
                            if d.translation.height > 120 || d.predictedEndTranslation.height > 320 {
                                kapat()
                            } else {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { cekme = 0 }
                            }
                        },
                    including: uygulama == nil ? .all : .subviews
                )
                .transition(.move(edge: .bottom))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(response: 0.5, dampingFraction: 0.84), value: acik)
    }

    private func kapat() {
        acik = false
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            cekme = 0
            uygulama = nil
        }
    }
}

// MARK: - Telefon

struct Telefon: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    @Binding var uygulama: String?
    let genislik: CGFloat
    let kapat: () -> Void

    var body: some View {
        let yukseklik = genislik / TelefonOlcu.oran
        let hap = TelefonOlcu.hap
        let kamera = TelefonOlcu.kamera

        ZStack(alignment: .topLeading) {
            Image("telefon")
                .resizable()
                .frame(width: genislik, height: yukseklik)

            Ekran(oyun: oyun, harita: harita, uygulama: $uygulama, kapat: kapat)
                .frame(width: genislik * (1 - TelefonOlcu.sol - TelefonOlcu.sag),
                       height: yukseklik * (1 - TelefonOlcu.ust - TelefonOlcu.alt))
                .clipShape(RoundedRectangle(cornerRadius: genislik * TelefonOlcu.kose, style: .continuous))
                .offset(x: genislik * TelefonOlcu.sol, y: yukseklik * TelefonOlcu.ust)

            Capsule()
                .fill(Color(white: 0.03))
                .frame(width: genislik * hap.width, height: yukseklik * hap.height)
                .offset(x: genislik * hap.minX, y: yukseklik * hap.minY)

            KameraMercegi()
                .frame(width: genislik * kamera.width, height: yukseklik * kamera.height)
                .offset(x: genislik * kamera.minX, y: yukseklik * kamera.minY)
        }
        .frame(width: genislik, height: yukseklik)
        .shadow(color: .black.opacity(0.35), radius: 30, y: 16)
    }
}

struct KameraMercegi: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.03))
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.25, green: 0.30, blue: 0.55), Color(white: 0.05)],
                                     center: .center, startRadius: 0, endRadius: 8))
                .scaleEffect(0.5)
        }
    }
}

// MARK: - Ekran: ana ekran ya da açık uygulama

struct Ekran: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    @Binding var uygulama: String?
    let kapat: () -> Void
    /// Alt çubuktan yukarı çekme miktarı (negatif). Uygulama parmağı izleyerek küçülür.
    @State private var cekis: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 393
            // 0 = uygulama tam açık, 1 = ana ekrana dönmek üzere.
            let ilerleme = min(1, max(0, -cekis / (geo.size.height * 0.45)))
            ZStack {
                AnaEkran(oyun: oyun) { secilen in
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { uygulama = secilen }
                }
                .scaleEffect(uygulama == nil ? 1 : 0.92 + 0.08 * ilerleme)
                .blur(radius: uygulama == nil ? 0 : 6 * (1 - ilerleme))

                if let u = uygulama, TelefonUygulamasi.acilabilir.contains(u) {
                    VStack(spacing: 0) {
                        DurumCubugu(oyun: oyun, k: k, koyu: true)
                            .frame(height: geo.size.height * 0.083)
                        Group {
                            switch u {
                            case "Kiralama":
                                KiralamaUygulamasi(oyun: oyun, harita: harita, k: k, kapat: kapat)
                            case "Ayarlar":
                                AyarlarUygulamasi(harita: harita, k: k)
                            case "İş İlanı":
                                IsIlaniUygulamasi(oyun: oyun, k: k)
                            case "Şirketim":
                                SirketimUygulamasi(oyun: oyun, k: k)
                            case "ŞAG":
                                SagUygulamasi(oyun: oyun, k: k)
                            case "Market":
                                MarketUygulamasi(k: k)
                            case "Mesajlar":
                                MesajlarUygulamasi(oyun: oyun, harita: harita, k: k)
                            case "İnternet":
                                InternetUygulamasi(oyun: oyun, harita: harita, k: k)
                            default:
                                EmptyView()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Color.clear.frame(height: 21 * k)
                    }
                    .background(Color.black)
                    .overlay(alignment: .bottom) { altCubuk(genislik: geo.size.width, k: k) }
                    .environment(\.colorScheme, .dark)
                    // Gerçek iPhone gibi: çekildikçe uygulama küçülür, köşeleri yuvarlanır, yukarı kayar.
                    .clipShape(RoundedRectangle(cornerRadius: 40 * k * ilerleme + 1, style: .continuous))
                    .scaleEffect(1 - 0.42 * ilerleme, anchor: .bottom)
                    .offset(y: cekis * 0.35)
                    .shadow(color: .black.opacity(0.35 * ilerleme), radius: 20 * k)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.3, anchor: .center).combined(with: .opacity),
                        removal: .scale(scale: 0.25, anchor: .bottom).combined(with: .opacity)))
                }
            }
        }
        .onChange(of: uygulama) { cekis = 0 }
    }

    /// Alt çubuk: geniş bir dokunma alanı; dokununca ya da yukarı çekince ana ekrana döner.
    /// Uygulamanın kendi kaydırmasından önce yakalar (highPriorityGesture).
    private func altCubuk(genislik: CGFloat, k: CGFloat) -> some View {
        Capsule()
            .fill(Color.white.opacity(0.9))
            .frame(width: genislik * 0.36, height: 5 * k)
            .padding(.bottom, 8 * k)
            .frame(maxWidth: .infinity, minHeight: 34 * k, alignment: .bottom)
            .contentShape(Rectangle())
            .onTapGesture { anaEkranaDon() }
            .highPriorityGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { d in cekis = min(0, d.translation.height) }
                    .onEnded { d in
                        if d.translation.height < -50 || d.predictedEndTranslation.height < -160 {
                            anaEkranaDon()
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { cekis = 0 }
                        }
                    }
            )
            .sensoryFeedback(.impact(weight: .light), trigger: uygulama == nil)
    }

    private func anaEkranaDon() {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            uygulama = nil
            cekis = 0
        }
    }
}

// MARK: - Ana ekran

struct TelefonUygulamasi: Identifiable {
    let id: String
    let simge: String
    let renkler: [Color]
    var yazi: String? = nil

    /// İçi yapılmış uygulamalar; diğerleri şimdilik sadece simge.
    static let acilabilir: Set<String> = ["ŞAG", "Kiralama", "Ayarlar", "İş İlanı", "Şirketim", "Market", "Mesajlar", "İnternet"]

    static let ekran: [TelefonUygulamasi] = [
        .init(id: "ŞAG", simge: "car.fill",
              renkler: [Color(red: 0.0, green: 0.86, blue: 0.48), Color(red: 0.0, green: 0.55, blue: 0.30)],
              yazi: "ŞAG"),
        .init(id: "Kiralama", simge: "key.fill",
              renkler: [Color(red: 0.10, green: 0.78, blue: 0.74), Color(red: 0.0, green: 0.52, blue: 0.52)]),
        .init(id: "İş İlanı", simge: "briefcase.fill",
              renkler: [Color(red: 0.62, green: 0.42, blue: 1.0), Color(red: 0.36, green: 0.18, blue: 0.78)]),
        .init(id: "Şirketim", simge: "building.2.fill",
              renkler: [Color(red: 0.98, green: 0.56, blue: 0.20), Color(red: 0.80, green: 0.30, blue: 0.08)]),
        .init(id: "Market", simge: "cart.fill",
              renkler: [Color(red: 0.30, green: 0.85, blue: 0.45), Color(red: 0.08, green: 0.60, blue: 0.30)]),
        .init(id: "Banka", simge: "building.columns.fill",
              renkler: [Color(red: 0.18, green: 0.30, blue: 0.62), Color(red: 0.07, green: 0.13, blue: 0.34)]),
        .init(id: "Yatırım", simge: "chart.line.uptrend.xyaxis",
              renkler: [Color(red: 0.16, green: 0.17, blue: 0.20), Color(red: 0.04, green: 0.04, blue: 0.06)]),
        .init(id: "Haberler", simge: "newspaper.fill",
              renkler: [Color(red: 1.0, green: 0.40, blue: 0.36), Color(red: 0.86, green: 0.16, blue: 0.22)]),
    ]

    static let rihtim: [TelefonUygulamasi] = [
        .init(id: "Ayarlar", simge: "gearshape.fill",
              renkler: [Color(white: 0.62), Color(white: 0.38)]),
        .init(id: "Mesajlar", simge: "bubble.left.fill",
              renkler: [Color(red: 0.22, green: 0.84, blue: 0.78), Color(red: 0.04, green: 0.58, blue: 0.60)]),
        .init(id: "İnternet", simge: "globe",
              renkler: [Color(red: 0.38, green: 0.68, blue: 1.0), Color(red: 0.10, green: 0.40, blue: 0.95)]),
    ]
}

struct AnaEkran: View {
    @ObservedObject var oyun: OyunDeposu
    let ac: (String) -> Void
    @State private var goster = false

    var body: some View {
        GeometryReader { geo in
            // Ölçek: gerçek iPhone ekranı 393 nokta genişliğinde.
            let k = geo.size.width / 393
            let simgeBoyu = 62 * k

            ZStack {
                DuvarKagidi()

                VStack(spacing: 0) {
                    DurumCubugu(oyun: oyun, k: k)
                        .frame(height: geo.size.height * 0.083)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4),
                              spacing: 22 * k) {
                        ForEach(Array(TelefonUygulamasi.ekran.enumerated()), id: \.element.id) { i, u in
                            UygulamaSimgesi(uygulama: u, boy: simgeBoyu, k: k, adGoster: true) { ac(u.id) }
                                .girisAnimasyonu(goster, sira: i)
                        }
                    }
                    .padding(.horizontal, 14 * k)
                    .padding(.top, 18 * k)

                    Spacer(minLength: 0)

                    HStack(spacing: 26 * k) {
                        ForEach(Array(TelefonUygulamasi.rihtim.enumerated()), id: \.element.id) { i, u in
                            UygulamaSimgesi(uygulama: u, boy: simgeBoyu, k: k, adGoster: false,
                                            rozet: u.id == "Mesajlar" ? (oyun.durum?.okunmamisMesaj ?? 0) : 0) { ac(u.id) }
                                .girisAnimasyonu(goster, sira: TelefonUygulamasi.ekran.count + i)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16 * k)
                    .cam(RoundedRectangle(cornerRadius: 34 * k, style: .continuous))
                    .padding(.horizontal, 12 * k)

                    Capsule()
                        .fill(.white.opacity(0.9))
                        .frame(width: geo.size.width * 0.36, height: 5 * k)
                        .padding(.top, 12 * k)
                        .padding(.bottom, 8 * k)
                }
            }
        }
        .onAppear {
            withAnimation { goster = true }
        }
    }
}

private extension View {
    /// Telefon açılınca simgeler sırayla yaylanarak belirir.
    func girisAnimasyonu(_ goster: Bool, sira: Int) -> some View {
        self
            .scaleEffect(goster ? 1 : 0.4)
            .opacity(goster ? 1 : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.62).delay(0.12 + Double(sira) * 0.05),
                       value: goster)
    }
}

/// Üst şerit: solda oyun saati, sağda çekim, Wi-Fi ve pil.
struct DurumCubugu: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    var koyu = false  // uygulama içinde: sistem rengi

    var body: some View {
        HStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let fark = oyun.sunucuSimdi.timeIntervalSinceNow
                Text(oyun.saat(oyun.oyunDakikasi(ctx.date.addingTimeInterval(fark))).saat)
                    .font(.system(size: 16 * k, weight: .semibold).monospacedDigit())
            }
            .frame(maxWidth: .infinity)

            Spacer().frame(width: 130 * k)

            HStack(spacing: 5 * k) {
                Image(systemName: "cellularbars")
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
            }
            .font(.system(size: 13 * k, weight: .semibold))
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(koyu ? AnyShapeStyle(HierarchicalShapeStyle.primary) : AnyShapeStyle(Color.white))
    }
}

struct UygulamaSimgesi: View {
    let uygulama: TelefonUygulamasi
    let boy: CGFloat
    let k: CGFloat
    let adGoster: Bool
    var rozet = 0
    var ac: () -> Void = {}
    @State private var dokunus = 0

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: boy * 0.225, style: .continuous)

        Button {
            dokunus += 1
            ac()
        } label: {
            VStack(spacing: 5 * k) {
                sekil
                    .fill(LinearGradient(colors: uygulama.renkler, startPoint: .top, endPoint: .bottom))
                    .frame(width: boy, height: boy)
                    .overlay { simge }
                    .overlay(sekil.stroke(.white.opacity(0.22), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.2), radius: 4 * k, y: 2 * k)
                    .overlay(alignment: .topTrailing) {
                        if rozet > 0 {
                            Text("\(rozet)")
                                .font(.system(size: 13 * k, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6 * k)
                                .frame(minWidth: 22 * k, minHeight: 22 * k)
                                .background(Capsule().fill(Color(red: 1.0, green: 0.23, blue: 0.19)))
                                .offset(x: 6 * k, y: -6 * k)
                                .transition(.scale.combined(with: .opacity))
                                .contentTransition(.numericText(value: Double(rozet)))
                        }
                    }
                    .animation(.spring(response: 0.4, dampingFraction: 0.6), value: rozet)

                if adGoster {
                    Text(uygulama.id)
                        .font(.system(size: 11.5 * k, weight: .medium))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 2)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(BasmaStili())
        .sensoryFeedback(.impact(weight: .light), trigger: dokunus)
    }

    @ViewBuilder private var simge: some View {
        if let yazi = uygulama.yazi {
            Text(yazi)
                .font(.system(size: boy * 0.3, weight: .black, design: .rounded))
                .foregroundStyle(.white)
        } else {
            Image(systemName: uygulama.simge)
                .font(.system(size: boy * 0.46, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

/// Yavaşça kıpırdayan renkli duvar kâğıdı (İstanbul akşamı tonları).
struct DuvarKagidi: View {
    var body: some View {
        GeometryReader { geo in
            let g = geo.size.width
            TimelineView(.animation) { ctx in
                let t = CGFloat(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000))
                ZStack {
                    LinearGradient(colors: [Color(red: 0.08, green: 0.13, blue: 0.36),
                                            Color(red: 0.33, green: 0.18, blue: 0.52),
                                            Color(red: 0.92, green: 0.50, blue: 0.34)],
                                   startPoint: .top, endPoint: .bottom)

                    Circle()
                        .fill(Renkler.ana.opacity(0.5))
                        .frame(width: g * 0.9)
                        .blur(radius: g * 0.18)
                        .offset(x: sin(t / 5) * g * 0.18, y: g * 0.55 + cos(t / 7) * g * 0.12)

                    Circle()
                        .fill(Color(red: 0.25, green: 0.75, blue: 0.95).opacity(0.38))
                        .frame(width: g * 0.8)
                        .blur(radius: g * 0.2)
                        .offset(x: cos(t / 6) * g * 0.22, y: -g * 0.6 + sin(t / 8) * g * 0.14)
                }
            }
        }
    }
}
