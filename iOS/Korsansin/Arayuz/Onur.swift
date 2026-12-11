import SwiftUI

// Onur (13.12): -100…100, 0'dan başlar. Beş bölge: Belalı · Yamuk · Sıradan · Sözü Geçer · Mert.
// Değişince ekranın üstünde sinematik çubuk belirir; ayrıntılı sayfa telefondaki Ayarlar → Onur.

enum OnurRenk {
    static let bolgeler: [Color] = [
        Color(red: 0.93, green: 0.22, blue: 0.24),  // Belalı
        Color(red: 1.00, green: 0.55, blue: 0.16),  // Yamuk
        Color(red: 0.62, green: 0.64, blue: 0.70),  // Sıradan
        Color(red: 0.16, green: 0.78, blue: 0.76),  // Sözü Geçer
        Color(red: 1.00, green: 0.80, blue: 0.20),  // Mert
    ]
    static func renk(_ no: Int) -> Color { bolgeler[min(max(no, 0), bolgeler.count - 1)] }
    /// -100 → 0, 100 → 1
    static func oran(_ onur: Int) -> Double { (Double(onur) + 100) / 200 }
}

/// Onur değişince ekranın üstünde beliren sinematik çubuk (RDR2 gibi): işaret eski yerinden yenisine kayar,
/// birkaç saniye sonra kaybolur. Bölge değiştiyse daha güçlü parlar.
struct SinematikOnur: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var balon: OyunDeposu.OnurBalonu?
    @State private var isaret = 0
    @State private var gorunur = false
    @State private var parilti = false

    var body: some View {
        ZStack {
            if let b = balon {
                let renk = OnurRenk.renk(bolgeNo(b))
                let iyi = b.degisim > 0
                VStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(renk)
                            .symbolEffect(.bounce, value: parilti)
                        Text(b.bolge.uppercased(with: Locale(identifier: "tr_TR")))
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .tracking(2.5)
                            .foregroundStyle(.white)
                            .id(b.bolge)
                            .transition(.scale(scale: 1.4).combined(with: .opacity))
                    }
                    OnurCubugu(onur: isaret, yukseklik: 7)
                        .frame(width: 220)
                        .shadow(color: renk.opacity(parilti ? (b.bolgeDegisti ? 0.95 : 0.7) : 0),
                                radius: parilti ? (b.bolgeDegisti ? 16 : 9) : 0)
                    Text("\(iyi ? "+" : "")\(b.degisim) Onur")
                        .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(iyi ? OnurRenk.renk(3) : OnurRenk.renk(0))
                        .scaleEffect(parilti ? 1.12 : 1)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .fill(RadialGradient(colors: [.black.opacity(0.78), .black.opacity(0)],
                                             center: .center, startRadius: 30, endRadius: 170))
                        .blur(radius: 8)
                )
                .scaleEffect(gorunur ? 1 : 0.86)
                .offset(y: gorunur ? 0 : -14)
                .opacity(gorunur ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: oyun.onurBalonu) { _, yeni in
            guard let yeni else { return }
            Task { await oynat(yeni) }
        }
        .sensoryFeedback(trigger: parilti) { _, acik in
            guard acik, let b = balon else { return nil }
            if b.bolgeDegisti { return .impact(weight: .heavy, intensity: 1) }
            return b.degisim > 0 ? .success : .warning
        }
    }

    /// Bölge rengi: güncel durumdaki bölgeyse onun sırası, değilse onurdan kaba tahmin.
    private func bolgeNo(_ b: OyunDeposu.OnurBalonu) -> Int {
        if let o = oyun.durum?.onur, o.bolge == b.bolge { return o.bolgeNo }
        return min(4, max(0, Int((Double(b.onur) + 100) / 40)))
    }

    private func oynat(_ b: OyunDeposu.OnurBalonu) async {
        balon = b
        isaret = b.onur - b.degisim
        parilti = false
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { gorunur = true }
        try? await Task.sleep(for: .seconds(0.5))
        guard balon?.id == b.id else { return }
        isaret = b.onur  // OnurCubugu işareti yaylanarak kaydırır
        withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { parilti = true }
        try? await Task.sleep(for: .seconds(b.bolgeDegisti ? 1.0 : 0.6))
        guard balon?.id == b.id else { return }
        withAnimation(.easeOut(duration: 0.6)) { parilti = false }
        try? await Task.sleep(for: .seconds(b.bolgeDegisti ? 2.8 : 2.2))
        guard balon?.id == b.id else { return }
        withAnimation(.easeIn(duration: 0.45)) { gorunur = false }
        try? await Task.sleep(for: .seconds(0.5))
        if balon?.id == b.id { balon = nil }
    }
}

/// -100…100 çubuğu: beş bölge rengi, onurun yerinde beyaz işaret.
struct OnurCubugu: View {
    let onur: Int
    var yukseklik: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                HStack(spacing: 1.5) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule().fill(OnurRenk.renk(i).opacity(0.85))
                    }
                }
                Circle()
                    .fill(.white)
                    .frame(width: yukseklik * 2, height: yukseklik * 2)
                    .shadow(color: .black.opacity(0.4), radius: 2)
                    .offset(x: g.size.width * OnurRenk.oran(onur) - yukseklik)
                    .animation(.spring(response: 0.7, dampingFraction: 0.7), value: onur)
            }
        }
        .frame(height: yukseklik)
    }
}

/// Ehliyete el konduysa üst şeritte kırmızı çip: kalan oyun günü.
struct EhliyetCipi: View {
    @ObservedObject var oyun: OyunDeposu

    var body: some View {
        if let e = oyun.durum?.ehliyet {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let dk = max(0, e.iadeAn.timeIntervalSince(oyun.sunucuSimdi)) * (oyun.durum?.zaman.hiz ?? 60) / 60
                HStack(spacing: 6) {
                    Image(systemName: "person.text.rectangle.fill")
                    Text("Ehliyet yok · \(Bicim.sure(dk))")
                        .monospacedDigit()
                }
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .renkliCam(Capsule(), renk: OnurRenk.renk(0))
            }
            .transition(.scale(scale: 0.7).combined(with: .opacity))
        }
    }
}

// MARK: - Onur sayfası

struct OnurSayfasiGorunumu: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var sayfa: OnurSayfasi?
    @State private var goster = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let s = sayfa {
                    ust(s)
                    etkiler(s)
                    kurallar(s)
                    gecmis(s)
                } else {
                    ProgressView().tint(.white).padding(.top, 80)
                }
            }
            .padding(20)
        }
        .background(OnurZemini(renk: OnurRenk.renk(sayfa?.bolgeNo ?? 2)))
        .environment(\.colorScheme, .dark)
        .task {
            sayfa = try? await Sunucu.onur()
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75)) { goster = true }
        }
    }

    private func ust(_ s: OnurSayfasi) -> some View {
        let renk = OnurRenk.renk(s.bolgeNo)
        return VStack(spacing: 14) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 54, weight: .bold))
                .foregroundStyle(renk.gradient)
                .shadow(color: renk.opacity(0.6), radius: 18)
                .scaleEffect(goster ? 1 : 0.4)
                .symbolEffect(.bounce, value: goster)
            Text(s.bolge)
                .font(.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(renk)
            Text("\(s.deger > 0 ? "+" : "")\(s.deger)")
                .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText(value: Double(s.deger)))

            VStack(spacing: 8) {
                OnurCubugu(onur: goster ? s.deger : 0, yukseklik: 10)
                HStack(spacing: 0) {
                    ForEach(Array(s.bolgeler.enumerated()), id: \.element) { i, b in
                        Text(b.ad)
                            .font(.system(size: 10.5, weight: i == s.bolgeNo ? .heavy : .semibold, design: .rounded))
                            .foregroundStyle(i == s.bolgeNo ? OnurRenk.renk(i) : Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    private func etkiler(_ s: OnurSayfasi) -> some View {
        VStack(spacing: 10) {
            EtkiSatiri(simge: "light.beacon.max.fill", ad: "Polis durdurma", yuzde: s.etkiler.polisYuzde, iyiEksi: true)
            EtkiSatiri(simge: "star.fill", ad: "ŞAG 5 yıldız", yuzde: s.etkiler.sagBesYildizYuzde, iyiEksi: false)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.06)))
        .opacity(goster ? 1 : 0)
        .offset(y: goster ? 0 : 20)
    }

    /// Onuru ne artırır, ne düşürür.
    @ViewBuilder
    private func kurallar(_ s: OnurSayfasi) -> some View {
        if let l = s.kurallar, !l.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Onuru ne değiştirir")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .padding(.leading, 4)
                VStack(spacing: 0) {
                    ForEach(Array(l.enumerated()), id: \.element.id) { i, k in
                        let iyi = k.degisim > 0
                        HStack(spacing: 12) {
                            Image(systemName: iyi ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(iyi ? OnurRenk.renk(3) : OnurRenk.renk(0))
                            Text(k.ad)
                                .font(.system(size: 15, weight: .semibold))
                            Spacer(minLength: 8)
                            Text("\(iyi ? "+" : "")\(k.degisim)")
                                .font(.system(size: 17, weight: .black, design: .rounded).monospacedDigit())
                                .foregroundStyle(iyi ? OnurRenk.renk(3) : OnurRenk.renk(0))
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 14)
                        .opacity(goster ? 1 : 0)
                        .offset(x: goster ? 0 : 30)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.15 + Double(i) * 0.05),
                                   value: goster)
                        if i < l.count - 1 { Divider().opacity(0.25).padding(.leading, 44) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.06)))
                Text("Bazı korsan durakları onuru düşük olanı üye almaz.")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
        }
    }

    private func gecmis(_ s: OnurSayfasi) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Geçmiş")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)
            if s.gecmis.isEmpty {
                Text("—")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            }
            ForEach(Array(s.gecmis.enumerated()), id: \.element.id) { i, g in
                HStack(spacing: 12) {
                    Text("\(g.degisim > 0 ? "+" : "")\(g.degisim)")
                        .font(.system(size: 17, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(g.degisim > 0 ? OnurRenk.renk(3) : OnurRenk.renk(0))
                        .frame(width: 44, alignment: .leading)
                    Text(g.metin)
                        .font(.system(size: 15, weight: .semibold))
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.05)))
                .opacity(goster ? 1 : 0)
                .offset(x: goster ? 0 : -30)
                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.25 + Double(min(i, 12)) * 0.04), value: goster)
            }
        }
    }
}

private struct EtkiSatiri: View {
    let simge: String
    let ad: String
    let yuzde: Int
    let iyiEksi: Bool  // eksi iyi mi (polis durdurması azalırsa iyi)

    var body: some View {
        let iyi = yuzde == 0 ? nil : (iyiEksi ? yuzde < 0 : yuzde > 0)
        HStack(spacing: 12) {
            Image(systemName: simge)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 24)
            Text(ad).font(.system(size: 15, weight: .semibold))
            Spacer()
            Text("%\(yuzde > 0 ? "+" : "")\(yuzde)")
                .font(.system(size: 17, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(iyi == nil ? Color.secondary : (iyi! ? OnurRenk.renk(3) : OnurRenk.renk(0)))
        }
    }
}

/// Onur sayfasının zemini: bölge renginde yavaşça dolaşan ışık.
private struct OnurZemini: View {
    let renk: Color
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                ZStack {
                    Color(red: 0.04, green: 0.04, blue: 0.06)
                    Circle()
                        .fill(renk.opacity(0.35))
                        .frame(width: g.size.width * 1.1)
                        .blur(radius: g.size.width * 0.25)
                        .offset(x: sin(t / 4) * g.size.width * 0.2, y: -g.size.height * 0.35 + cos(t / 5) * 20)
                }
            }
        }
        .ignoresSafeArea()
    }
}
