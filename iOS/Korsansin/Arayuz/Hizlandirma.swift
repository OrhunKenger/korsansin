import SwiftUI

/// Yakıtın altındaki 2x tuşu. Basınca 1 jeton harcanır: oyun saati (araba dahil her şey) çarpan kadar hızlı akar.
/// Açıkken basmak süreyi uzatır.
struct HizlandirmaTusu: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var basma = 0

    var body: some View {
        if let h = oyun.durum?.hizlandirma {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let kalan = max(0, oyun.hizBitis?.timeIntervalSince(ctx.date) ?? 0)
                let acik = kalan > 0
                Button {
                    basma += 1
                    Task { await oyun.hizlandir() }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 12, weight: .heavy))
                            .symbolEffect(.variableColor.iterative.reversing, isActive: acik)
                        Text(verbatim: "\(carpanMetni(h.carpan))x")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                        if acik {
                            Text(sureMetni(kalan))
                                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                .contentTransition(.numericText(countsDown: true))
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                        Rectangle().fill(.primary.opacity(0.18)).frame(width: 1, height: 14)
                        Image(systemName: "hexagon.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(acik ? Color.black.opacity(0.7) : Renkler.ana)
                        Text(verbatim: "\(h.jeton)")
                            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(value: Double(h.jeton)))
                    }
                    .foregroundStyle(acik ? Color.black : Color.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .arkaPlan(acik)
                    .shadow(color: Renkler.ana.opacity(acik ? 0.55 : 0), radius: acik ? 10 : 0)
                }
                .buttonStyle(BasmaStili())
                .disabled(h.jeton == 0 || oyun.isleniyor)
                .opacity(h.jeton == 0 && !acik ? 0.45 : 1)
                .animation(.spring(response: 0.5, dampingFraction: 0.72), value: acik)
                .animation(.snappy, value: Int(kalan))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: h.jeton)
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: basma)
        }
    }

    private func carpanMetni(_ c: Double) -> String {
        c == c.rounded() ? String(Int(c)) : String(format: "%.1f", c)
    }

    /// "4:59"
    private func sureMetni(_ sn: TimeInterval) -> String {
        let t = Int(sn.rounded(.up))
        return "\(t / 60):" + String(format: "%02d", t % 60)
    }
}

private extension View {
    @ViewBuilder
    func arkaPlan(_ acik: Bool) -> some View {
        if acik {
            renkliCam(Capsule(), renk: Renkler.ana)
        } else {
            cam(Capsule(), etkilesimli: true)
        }
    }
}
