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
                    .presentationDetents([.height(380)])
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

/// Yakıt alma: istasyona gitmeden, ekrandan. Hızlı tutarlar ya da depoyu doldur.
struct YakitKarti: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var alinan = 0

    private let tutarlar = [500_00, 1000_00, 2000_00]

    var body: some View {
        if let y = oyun.durum?.yakit {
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
                    YakitCubugu(oran: y.oran)
                        .frame(height: 14)
                    HStack {
                        Text("\(Bicim.litre(y.litre)) / \(Bicim.litre(y.depoL))")
                            .contentTransition(.numericText(value: y.litre))
                        Spacer()
                        Text("Para: \(Bicim.para(oyun.durum?.paraKurus ?? 0))")
                            .contentTransition(.numericText(value: Double(oyun.durum?.paraKurus ?? 0)))
                    }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: y.litre)
                }

                HStack(spacing: 10) {
                    ForEach(tutarlar, id: \.self) { t in
                        Button {
                            Task { if await oyun.yakitAl(tutarKurus: t) { alinan += 1 } }
                        } label: {
                            VStack(spacing: 2) {
                                Text(Bicim.para(t))
                                    .font(.system(size: 17, weight: .bold, design: .rounded))
                                Text("≈ \(Bicim.litre(min(y.bos, Double(t) / Double(max(y.fiyatKurus, 1)))))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .cam(RoundedRectangle(cornerRadius: 20, style: .continuous), etkilesimli: true)
                        }
                    }
                }

                let dolumTutar = Int((y.bos * Double(y.fiyatKurus)).rounded())
                Button {
                    Task { if await oyun.yakitAl(doldur: true) { alinan += 1 } }
                } label: {
                    HStack {
                        Image(systemName: "fuelpump.fill")
                        Text("Depoyu doldur")
                        Spacer()
                        Text(Bicim.para(dolumTutar))
                    }
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 22)
                    .frame(height: 56)
                    .renkliCam(Capsule(), renk: Renkler.ana)
                }
            }
            .buttonStyle(BasmaStili())
            .disabled(oyun.isleniyor || y.bos < 0.01)
            .opacity(y.bos < 0.01 ? 0.6 : 1)
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .sensoryFeedback(.success, trigger: alinan)
        }
    }
}
