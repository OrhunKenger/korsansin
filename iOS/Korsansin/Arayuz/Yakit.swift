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
                TumYakitlarKarti(oyun: oyun)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(34)
                    .presentationBackground(.black)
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

/// Yakıt penceresi: bütün arabalar alt alta, tek tek ya da toplu doldurma (Şirketim → Yakıt ile aynı liste).
struct TumYakitlarKarti: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var veri: SirketimVerisi?
    @State private var hata: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Yakıt")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                Spacer()
                Text(Bicim.para(oyun.durum?.paraKurus ?? 0))
                    .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Renkler.para)
                    .contentTransition(.numericText(value: Double(oyun.durum?.paraKurus ?? 0)))
                    .animation(.spring(response: 0.5, dampingFraction: 0.8), value: oyun.durum?.paraKurus)
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 4)

            Group {
                if let veri {
                    YakitSekmesi(veri: veri, oyun: oyun, k: 1) { await yukle() }
                } else if let hata {
                    Text(hata).font(.system(size: 13)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .transition(.opacity)
        }
        .environment(\.colorScheme, .dark)
        .task { await yukle() }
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
