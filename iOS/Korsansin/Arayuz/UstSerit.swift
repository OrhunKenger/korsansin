import SwiftUI

/// Üst şerit: solda seviye (geri), sağda oyun saati ve para.
struct UstSerit: View {
    @ObservedObject var harita: HaritaDurumu
    @ObservedObject var oyun: OyunDeposu

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                SeviyeBasligi(durum: harita)
                OnurCipi(oyun: oyun) { harita.onurAcik = true }
                EhliyetCipi(oyun: oyun)
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: oyun.durum?.ehliyet)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 8) {
                SaatVePara(oyun: oyun)
                YakitGostergesi(oyun: oyun)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }
}

struct SaatVePara: View {
    @ObservedObject var oyun: OyunDeposu
    @State private var balon: OyunDeposu.Kazanc?

    var body: some View {
        HStack(spacing: 12) {
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let s = oyun.saat(oyun.oyunDakikasi(ctx.date.addingTimeInterval(oyunFarki)))
                VStack(alignment: .trailing, spacing: 0) {
                    Text(s.saat)
                        .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                    Text(s.tarih)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .animation(.snappy, value: s.saat)
            }

            Rectangle().fill(.primary.opacity(0.15)).frame(width: 1, height: 28)

            Text(Bicim.para(oyun.durum?.paraKurus ?? 0))
                .font(.system(size: 17, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle((oyun.durum?.paraKurus ?? 0) < 0 ? Renkler.varis : Color.primary)
                .contentTransition(.numericText(value: Double(oyun.durum?.paraKurus ?? 0)))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: oyun.durum?.paraKurus)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .cam(Capsule())
        .overlay(alignment: .bottomTrailing) {
            if let balon {
                KazancBalonu(kurus: balon.kurus)
                    .id(balon.id)
                    .offset(y: 34)
            }
        }
        .onChange(of: oyun.kazanc) { _, yeni in
            balon = yeni
            Task {
                try? await Task.sleep(for: .seconds(2.2))
                if balon?.id == yeni?.id { balon = nil }
            }
        }
        .sensoryFeedback(.success, trigger: oyun.kazanc)
    }

    /// Telefon saati ile sunucu saati arasındaki fark (oyun saati sunucuya göre akar).
    private var oyunFarki: TimeInterval { oyun.sunucuSimdi.timeIntervalSinceNow }
}

/// "+763 ₺" yazısı: belirir, yukarı süzülür, kaybolur.
struct KazancBalonu: View {
    let kurus: Int
    @State private var goster = false

    var body: some View {
        Text("+\(Bicim.para(kurus))")
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(Renkler.para)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .cam(Capsule())
            .scaleEffect(goster ? 1 : 0.5)
            .offset(y: goster ? 0 : -20)
            .opacity(goster ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { goster = true }
                withAnimation(.easeIn(duration: 0.4).delay(1.7)) { goster = false }
            }
    }
}
