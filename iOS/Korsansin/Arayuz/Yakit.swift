import SwiftUI

/// Yakıt rengi: dolu yeşil, yarıdan aşağı sarı, %15'ten aşağı kırmızı.
func yakitRengi(_ oran: Double) -> Color {
    switch oran {
    case 0.5...: Renkler.para
    case 0.15..<0.5: Renkler.ana
    default: Renkler.varis
    }
}

/// Üst şeritteki küçük yakıt göstergesi; basınca yakıt alma kartı açılır.
struct YakitGostergesi: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var kartAcik = false

    var body: some View {
        if let y = oyun.durum?.yakit {
            Button { kartAcik = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: y.tur == "elektrik" ? "bolt.fill" : "fuelpump.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(yakitRengi(y.oran))
                        .symbolEffect(.pulse, isActive: y.oran < 0.15)
                    YakitCubugu(oran: y.oran)
                        .frame(width: 46, height: 6)
                    Text(Bicim.litre(y.litre))
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: y.litre))
                        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: y.litre)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .cam(Capsule(), etkilesimli: true)
            }
            .buttonStyle(BasmaStili())
            .sheet(isPresented: $kartAcik) {
                YakitKarti(oyun: oyun)
                    .presentationDetents([.height(300)])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(34)
            }
        }
    }
}

struct YakitCubugu: View {
    let oran: Double

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.12))
                Capsule()
                    .fill(yakitRengi(oran).gradient)
                    .frame(width: max(g.size.height, g.size.width * oran))
            }
        }
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: oran)
    }
}

/// Yakıt alma: istasyona gitmeden, ekrandan. Tek tuş: depoyu doldur.
/// Basınca beklemeden dolum başlar (depo dolar, para düşer); sunucu onaylayınca "Doldu" deyip kapanır,
/// hata olursa eski hâline döner.
struct YakitKarti: View {
    @ObservedObject var oyun: OyunDeposu
    @Environment(\.dismiss) private var kapat
    @State private var asama = Asama.hazir
    @State private var dokunus = 0
    @State private var alinan = 0
    @State private var pompa = false

    private enum Asama { case hazir, dolduruluyor, doldu }

    var body: some View {
        if let y = oyun.durum?.yakit {
            let dolumTutar = Int((y.bos * Double(y.fiyatKurus)).rounded())
            let para = oyun.durum?.paraKurus ?? 0
            // Dolum sürerken gösterilen değerler (sunucu yanıtı gelene kadar).
            let doluyor = asama != .hazir
            let gosterilenLitre = doluyor ? y.depoL : y.litre
            let gosterilenOran = doluyor ? 1 : y.oran
            let gosterilenPara = asama == .dolduruluyor ? para - dolumTutar : para

            VStack(spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(y.ad)
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                        Text(y.model)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Bicim.para(y.fiyatKurus, kurusla: true))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                        Text(y.tur == "elektrik" ? "kWh fiyatı" : "litre fiyatı")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(spacing: 8) {
                    YakitCubugu(oran: gosterilenOran)
                        .frame(height: 14)
                        .overlay {
                            // Dolarken çubuğun üstünden akan ışık.
                            if doluyor {
                                GeometryReader { g in
                                    LinearGradient(colors: [.clear, .white.opacity(0.6), .clear],
                                                   startPoint: .leading, endPoint: .trailing)
                                        .frame(width: g.size.width * 0.3)
                                        .offset(x: pompa ? g.size.width : -g.size.width * 0.3)
                                }
                                .clipShape(Capsule())
                                .allowsHitTesting(false)
                            }
                        }
                    HStack {
                        Text("\(Bicim.litre(gosterilenLitre)) / \(Bicim.litre(y.depoL))")
                            .contentTransition(.numericText(value: gosterilenLitre))
                        Spacer()
                        Text("Para: \(Bicim.para(gosterilenPara))")
                            .contentTransition(.numericText(value: Double(gosterilenPara)))
                    }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                .animation(.easeInOut(duration: 0.9), value: gosterilenLitre)
                .animation(.easeInOut(duration: 0.9), value: gosterilenPara)

                Button {
                    doldur(dolumTutar)
                } label: {
                    HStack {
                        switch asama {
                        case .hazir:
                            Image(systemName: "fuelpump.fill")
                            Text("Depoyu doldur")
                            Spacer()
                            Text(Bicim.para(dolumTutar))
                        case .dolduruluyor:
                            Image(systemName: "fuelpump.fill")
                                .symbolEffect(.pulse, options: .repeating)
                            Text("Dolduruluyor")
                            Spacer()
                            ProgressView().tint(.black)
                        case .doldu:
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .symbolEffect(.bounce, value: alinan)
                            Text("Doldu")
                            Spacer()
                        }
                    }
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 22)
                    .frame(height: 56)
                    .renkliCam(Capsule(), renk: asama == .doldu ? Renkler.para : Renkler.ana)
                    .contentTransition(.opacity)
                }
                .buttonStyle(BasmaStili())
                .disabled(asama != .hazir || oyun.isleniyor || y.bos < 0.01)
                .opacity(asama == .hazir && y.bos < 0.01 ? 0.6 : 1)
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: asama)
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .sensoryFeedback(.impact(weight: .medium), trigger: dokunus)
            .sensoryFeedback(.success, trigger: alinan)
        }
    }

    private func doldur(_ tutar: Int) {
        guard asama == .hazir else { return }
        dokunus += 1
        asama = .dolduruluyor
        pompa = false
        withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { pompa = true }
        Task {
            let basladi = Date()
            let tamam = await oyun.yakitAl(doldur: true)
            // Dolum animasyonu bitmeden "Doldu" denmesin.
            let kalan = 0.9 - Date().timeIntervalSince(basladi)
            if kalan > 0 { try? await Task.sleep(for: .seconds(kalan)) }
            if tamam {
                alinan += 1
                asama = .doldu
                try? await Task.sleep(for: .seconds(0.8))
                kapat()
            } else {
                asama = .hazir
            }
            pompa = false
        }
    }
}
