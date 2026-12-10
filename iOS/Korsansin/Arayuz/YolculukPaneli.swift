import SwiftUI

/// Yolculuk sürerken alt panel: nereye gidiliyor, ne kadar kaldı, tek ana tuş.
/// Tuş araba varınca açılır ve nabız gibi atar.
struct YolculukPaneli: View {
    let yolculuk: Yolculuk
    @ObservedObject var oyun: OyunDeposu

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { ctx in
            let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
            let asama = oyun.asama(an)
            let bilgi = Bilgi(asama: asama, yolculuk: yolculuk, oyun: oyun, an: an)

            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    Avatar(ad: yolculuk.yolcuAdi)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bilgi.baslik)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        YerSatiri(yer: bilgi.hedef)
                    }
                    Spacer(minLength: 0)
                    Text(Bicim.para(yolculuk.ucretKurus))
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(Renkler.para)
                }

                VStack(spacing: 6) {
                    IlerlemeCubugu(oran: bilgi.oran, renk: bilgi.yolcuArabada ? .blue : .gray)
                    HStack {
                        Text(bilgi.vardi ? "Varıldı" : "\(Bicim.dakika(bilgi.kalanDk)) kaldı")
                            .contentTransition(.numericText())
                        Spacer()
                        Text("Varış \(oyun.saat(oyun.oyunDakikasi(an) + bilgi.kalanDk).saat)")
                    }
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                AnaTus(baslik: bilgi.tusBasligi, acik: bilgi.vardi && !oyun.isleniyor) {
                    Task {
                        if bilgi.yolcuArabada { await oyun.parayiAl() } else { await oyun.yolcuyuAl() }
                    }
                }
                .sensoryFeedback(.impact(weight: .heavy), trigger: bilgi.vardi)
            }
            .padding(18)
            .cam(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
    }

    struct Bilgi {
        let baslik: String
        let hedef: Yer
        let oran: Double
        let kalanDk: Double
        let vardi: Bool
        let yolcuArabada: Bool
        let tusBasligi: String

        @MainActor
        init(asama: OyunDeposu.Asama, yolculuk y: Yolculuk, oyun: OyunDeposu, an: Date) {
            switch asama {
            case .goturuluyor, .varildi:
                yolcuArabada = true
                hedef = y.varis
                let gecen = oyun.gecenDakika(y.alisAn, an)
                oran = y.yolculukRota.sureDk > 0 ? min(1, gecen / y.yolculukRota.sureDk) : 1
                kalanDk = max(0, y.yolculukRota.sureDk - gecen)
                vardi = { if case .varildi = asama { return true } else { return false } }()
                baslik = vardi ? "Varıldı" : "Yolcuyla gidiliyor"
                tusBasligi = "Parayı Al"
            default:
                yolcuArabada = false
                hedef = y.alis
                let gecen = oyun.gecenDakika(y.kabulAn, an)
                oran = y.alisaRota.sureDk > 0 ? min(1, gecen / y.alisaRota.sureDk) : 1
                kalanDk = max(0, y.alisaRota.sureDk - gecen)
                vardi = { if case .yolcuyaVarildi = asama { return true } else { return false } }()
                baslik = vardi ? "Yolcu seni bekliyor" : "Yolcuya gidiliyor"
                tusBasligi = "Yolcuyu Al"
            }
        }
    }
}

struct IlerlemeCubugu: View {
    let oran: Double
    let renk: Color

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.18))
                Capsule()
                    .fill(renk.gradient)
                    .frame(width: max(8, g.size.width * oran))
            }
        }
        .frame(height: 8)
    }
}

/// Tek ana tuş: kapalıyken soluk, açılınca sarı ve nabız gibi atar.
struct AnaTus: View {
    let baslik: String
    let acik: Bool
    let eylem: () -> Void
    @State private var nabiz = false

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 8) {
                if !acik { Image(systemName: "hourglass") }
                Text(baslik)
            }
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(acik ? .black : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .modifier(TusZemini(acik: acik))
            .scaleEffect(acik && nabiz ? 1.03 : 1)
        }
        .buttonStyle(BasmaStili())
        .disabled(!acik)
        .onChange(of: acik) { _, yeni in
            nabiz = false
            if yeni {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { nabiz = true }
            }
        }
        .onAppear {
            if acik { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { nabiz = true } }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: acik)
    }
}

private struct TusZemini: ViewModifier {
    let acik: Bool
    func body(content: Content) -> some View {
        if acik {
            content.renkliCam(Capsule(), renk: Renkler.ana)
        } else {
            content.cam(Capsule())
        }
    }
}

/// Yolcu beklenirken: nefes alan nokta.
struct BeklemeHapi: View {
    @State private var nefes = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Renkler.ana.opacity(0.35))
                    .frame(width: 22, height: 22)
                    .scaleEffect(nefes ? 1.2 : 0.6)
                    .opacity(nefes ? 0 : 1)
                Circle().fill(Renkler.ana).frame(width: 10, height: 10)
            }
            Text("Yolcu bekleniyor")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .cam(Capsule())
        .onAppear {
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { nefes = true }
        }
    }
}
