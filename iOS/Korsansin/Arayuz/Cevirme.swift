import SwiftUI

// Polis çevirmesi (13.12). Yolcu varken durdurulunca alt panelin yerine bu kart gelir:
// üstte çakar, polisin sorusu, dört büyük seçenek (şansı, onur etkisi, yakalanırsan ne olacağı).
// Yolcunun adı ve gideceği yer bu sırada görünmez: "Akrabam" deyip sorguya düşersen aklında olmalı.

enum PolisRenk {
    static let kirmizi = Color(red: 1.0, green: 0.18, blue: 0.22)
    static let mavi = Color(red: 0.16, green: 0.42, blue: 1.0)
    static func sans(_ etiket: String?) -> Color {
        switch etiket {
        case "Yüksek": return Color(red: 0.20, green: 0.80, blue: 0.40)
        case "Orta": return Color(red: 1.0, green: 0.62, blue: 0.10)
        case "Düşük": return Color(red: 1.0, green: 0.30, blue: 0.28)
        default: return .secondary
        }
    }
}

/// Kırmızı-mavi yanıp sönen çakar şeridi.
struct Cakar: View {
    var yukseklik: CGFloat = 6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
            let faz = Int(ctx.date.timeIntervalSinceReferenceDate * 5) % 4
            HStack(spacing: 0) {
                Capsule().fill(PolisRenk.kirmizi.opacity(faz % 2 == 0 ? 1 : 0.18))
                    .shadow(color: PolisRenk.kirmizi.opacity(faz % 2 == 0 ? 0.9 : 0), radius: 10)
                Capsule().fill(PolisRenk.mavi.opacity(faz % 2 == 1 ? 1 : 0.18))
                    .shadow(color: PolisRenk.mavi.opacity(faz % 2 == 1 ? 0.9 : 0), radius: 10)
            }
            .frame(height: yukseklik)
        }
    }
}

struct CevirmeKarti: View {
    let yolculuk: Yolculuk
    let durdurma: YolculukCevirmesi.Durdurma
    @ObservedObject var oyun: OyunDeposu
    @State private var ekran: Ekran = .secim
    @State private var cevaplar: [Int] = []
    @State private var salla = false

    enum Ekran: Equatable { case secim, rusvet, kac }

    var body: some View {
        VStack(spacing: 14) {
            Cakar()
                .padding(.horizontal, 30)
            baslik
            Group {
                if let sorgu = durdurma.sorgu {
                    sorguGorunumu(sorgu)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                } else {
                    switch ekran {
                    case .secim:
                        secimler
                            .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity))
                    case .rusvet:
                        rusvetEkrani
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    case .kac:
                        kacEkrani
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    }
                }
            }
            .disabled(oyun.isleniyor)
        }
        .padding(18)
        .cam(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous)
            .stroke(LinearGradient(colors: [PolisRenk.kirmizi.opacity(0.8), PolisRenk.mavi.opacity(0.8)],
                                   startPoint: .leading, endPoint: .trailing), lineWidth: 1.5))
        .offset(x: salla ? -8 : 0)
        .animation(.spring(response: 0.42, dampingFraction: 0.85), value: ekran)
        .animation(.spring(response: 0.42, dampingFraction: 0.85), value: durdurma.sorgu)
        .sensoryFeedback(.warning, trigger: durdurma.an)
        .onAppear {
            withAnimation(.spring(response: 0.08, dampingFraction: 0.2).repeatCount(5, autoreverses: true)) { salla = true }
            Task {
                try? await Task.sleep(for: .seconds(0.45))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { salla = false }
            }
        }
    }

    // MARK: Başlık: nokta ve polisin sözü

    private var baslik: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(LinearGradient(colors: [PolisRenk.mavi, Color(red: 0.05, green: 0.12, blue: 0.40)],
                                             startPoint: .top, endPoint: .bottom))
                Image(systemName: "shield.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(durdurma.tur == "sivil" ? "Sivil ekip" : "Polis çevirmesi")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(PolisRenk.kirmizi)
                    .textCase(.uppercase)
                Text(polisSozu)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                if durdurma.tur != "sivil" {
                    Label(durdurma.ad, systemImage: "mappin.and.ellipse")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var polisSozu: String {
        if let s = durdurma.sorgu { return cevaplar.count < s.sorular.count ? s.sorular[cevaplar.count].soru : "…" }
        switch ekran {
        case .rusvet: return durdurma.polisIstedi.map { "\(Bicim.para($0)) ver, unutalım." } ?? "Ehliyet, ruhsat. Yanındaki kim?"
        default: return "Ehliyet, ruhsat. Yanındaki kim?"
        }
    }

    // MARK: Dört seçenek

    private var secimler: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(durdurma.secenekler) { s in
                SecenekTusu(secenek: s, polisIstedi: s.id == "rusvet" ? durdurma.polisIstedi : nil) { sec(s) }
            }
        }
    }

    private func sec(_ s: YolculukCevirmesi.Secenek) {
        switch s.id {
        case "rusvet": ekran = .rusvet
        case "kac": ekran = .kac
        default: Task { await oyun.cevirmeKarar(s.id) }
        }
    }

    // MARK: Rüşvet: tutar seç

    private var rusvetEkrani: some View {
        let s = durdurma.secenek("rusvet")
        return VStack(spacing: 10) {
            ForEach(s?.tutarlar ?? []) { t in
                Button { Task { await oyun.cevirmeKarar("rusvet", tutarKurus: t.kurus) } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: t.istedi ? "hand.raised.fill" : "banknote.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(t.istedi ? Renkler.ana : Renkler.para)
                            .frame(width: 26)
                        Text(Bicim.para(t.kurus))
                            .font(.system(size: 19, weight: .heavy, design: .rounded).monospacedDigit())
                        if t.istedi {
                            Text("İstenen")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Renkler.ana))
                        }
                        Spacer()
                        SansCipi(etiket: t.sansEtiketi)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 54)
                    .cam(RoundedRectangle(cornerRadius: 18, style: .continuous), etkilesimli: true)
                    .opacity(t.yetiyor ? 1 : 0.4)
                }
                .buttonStyle(BasmaStili())
                .disabled(!t.yetiyor)
            }
            if let s {
                SonucSatiri(onur: s.onur, yakalanirsa: s.yakalanirsa)
            }
            GeriTusu { ekran = .secim }
        }
    }

    // MARK: Kaç: onay

    private var kacEkrani: some View {
        let s = durdurma.secenek("kac")
        return VStack(spacing: 12) {
            if let s {
                HStack {
                    Text("Şans").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if let e = s.sansEtiketi { SansCipi(etiket: e) }
                }
                SonucSatiri(onur: s.onur, yakalanirsa: s.yakalanirsa)
            }
            Button { Task { await oyun.cevirmeKarar("kac") } } label: {
                Label("Gaza bas", systemImage: "hare.fill")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .renkliCam(Capsule(), renk: PolisRenk.kirmizi)
            }
            .buttonStyle(BasmaStili())
            GeriTusu { ekran = .secim }
        }
    }

    // MARK: Çapraz sorgu

    private func sorguGorunumu(_ sorgu: YolculukCevirmesi.Sorgu) -> some View {
        let i = min(cevaplar.count, sorgu.sorular.count - 1)
        let soru = sorgu.sorular[i]
        return VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<sorgu.sorular.count, id: \.self) { n in
                    Capsule().fill(n < cevaplar.count ? Renkler.ana : (n == cevaplar.count ? Color.white.opacity(0.6) : Color.white.opacity(0.15)))
                        .frame(height: 4)
                }
            }
            ForEach(Array(soru.secenekler.enumerated()), id: \.offset) { n, metin in
                Button { cevapla(n, sorgu) } label: {
                    Text(metin)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .cam(RoundedRectangle(cornerRadius: 18, style: .continuous), etkilesimli: true)
                }
                .buttonStyle(BasmaStili())
            }
        }
        .id(i)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: cevaplar)
    }

    private func cevapla(_ n: Int, _ sorgu: YolculukCevirmesi.Sorgu) {
        guard cevaplar.count < sorgu.sorular.count else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { cevaplar.append(n) }
        if cevaplar.count == sorgu.sorular.count {
            let gonder = cevaplar
            Task { await oyun.cevirmeCevap(gonder) }
        }
    }
}

/// 2×2 ızgaradaki seçenek: simge, ad, şans, onur ve yakalanırsan.
private struct SecenekTusu: View {
    let secenek: YolculukCevirmesi.Secenek
    let polisIstedi: Int?
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: simge)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(renk)
                        .symbolEffect(.pulse, isActive: polisIstedi != nil)
                    Spacer(minLength: 0)
                    if let e = secenek.sansEtiketi {
                        SansCipi(etiket: e)
                    } else if polisIstedi != nil {
                        SansCipi(etiket: "İstiyor")
                    }
                }
                Text(secenek.ad)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 4) {
                    Image(systemName: "shield.lefthalf.filled")
                    Text("\(secenek.onur > 0 ? "+" : "")\(secenek.onur)")
                }
                .foregroundStyle(secenek.onur > 0 ? OnurRenk.renk(3) : OnurRenk.renk(0))
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(Bicim.para(secenek.yakalanirsa.kurus))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(Renkler.varis.opacity(0.9))
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .cam(RoundedRectangle(cornerRadius: 20, style: .continuous), etkilesimli: true)
        }
        .buttonStyle(BasmaStili())
    }

    private var simge: String {
        switch secenek.id {
        case "akraba": return "person.2.fill"
        case "rusvet": return "banknote.fill"
        case "kac": return "hare.fill"
        default: return "hand.raised.fill"
        }
    }

    private var renk: Color {
        switch secenek.id {
        case "akraba": return Color(red: 0.55, green: 0.70, blue: 1.0)
        case "rusvet": return Renkler.para
        case "kac": return PolisRenk.kirmizi
        default: return OnurRenk.renk(3)
        }
    }
}

struct SansCipi: View {
    let etiket: String
    var body: some View {
        Text(etiket)
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(etiket == "İstiyor" ? Color.black : PolisRenk.sans(etiket))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(etiket == "İstiyor" ? Renkler.ana : PolisRenk.sans(etiket).opacity(0.18)))
    }
}

/// Seçeneğin bedeli: onur ve yakalanırsan ödenecek, ehliyet günü.
private struct SonucSatiri: View {
    let onur: Int
    let yakalanirsa: YolculukCevirmesi.Yakalanirsa

    var body: some View {
        HStack(spacing: 14) {
            Label("\(onur > 0 ? "+" : "")\(onur)", systemImage: "shield.lefthalf.filled")
                .foregroundStyle(onur > 0 ? OnurRenk.renk(3) : OnurRenk.renk(0))
            Spacer()
            Label(Bicim.para(yakalanirsa.kurus), systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Renkler.varis)
            Label("\(yakalanirsa.ehliyetGun) g", systemImage: "person.text.rectangle.fill")
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
        .padding(.horizontal, 4)
    }
}

private struct GeriTusu: View {
    let eylem: () -> Void
    var body: some View {
        Button(action: eylem) {
            Label("Geri", systemImage: "chevron.left")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
        }
        .buttonStyle(BasmaStili())
    }
}

// MARK: - Sonuç ekranı

/// Çevirmenin sonucu: kurtuldun (yeşil patlama, yola devam) ya da yakalandın (kalemler tek tek sayarak).
struct CevirmeSonucEkrani: View {
    let bildirim: Bildirim
    let kapat: () -> Void
    @State private var goster = false
    @State private var gorunenKalem = 0
    @State private var patlama = false

    private var kurtuldu: Bool { bildirim.veri?.sonuc == "kurtuldu" }
    private var kalemler: [Kalem] { bildirim.veri?.kalemler ?? [] }
    private var renk: Color { kurtuldu ? Renkler.para : PolisRenk.kirmizi }

    var body: some View {
        ZStack {
            Color.black.opacity(goster ? 0.6 : 0)
                .ignoresSafeArea()
            RadialGradient(colors: [renk.opacity(0.55), .clear], center: .center, startRadius: 10,
                           endRadius: patlama ? 520 : 40)
                .ignoresSafeArea()
                .opacity(goster ? 1 : 0)

            VStack(spacing: 18) {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .stroke(renk.opacity(0.5), lineWidth: 3)
                            .frame(width: 96, height: 96)
                            .scaleEffect(patlama ? 2.2 + Double(i) * 0.6 : 0.6)
                            .opacity(patlama ? 0 : 0.9)
                            .animation(.easeOut(duration: 1.1).delay(Double(i) * 0.12), value: patlama)
                    }
                    Circle().fill(renk.gradient).frame(width: 96, height: 96)
                        .shadow(color: renk.opacity(0.7), radius: 24)
                    Image(systemName: kurtuldu ? "checkmark.shield.fill" : "xmark.shield.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(.white)
                        .symbolEffect(.bounce, value: patlama)
                }
                .scaleEffect(goster ? 1 : 0.3)

                VStack(spacing: 6) {
                    Text(kurtuldu ? "Kurtuldun" : "Yakalandın")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(renk)
                    Text(bildirim.metin)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .opacity(goster ? 1 : 0)
                .offset(y: goster ? 0 : 16)

                if !kalemler.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(Array(kalemler.enumerated()), id: \.offset) { i, k in
                            if i < gorunenKalem {
                                HStack {
                                    Text(k.ad).font(.system(size: 15, weight: .semibold))
                                    Spacer()
                                    Text("−\(Bicim.para(k.kurus))")
                                        .font(.system(size: 16, weight: .heavy, design: .rounded).monospacedDigit())
                                        .foregroundStyle(Renkler.varis)
                                }
                                .transition(.move(edge: .leading).combined(with: .opacity))
                            }
                        }
                        if !kurtuldu, gorunenKalem >= kalemler.count {
                            Divider().overlay(.white.opacity(0.2))
                            HStack {
                                Text("Toplam").font(.system(size: 16, weight: .heavy))
                                Spacer()
                                Text("−\(Bicim.para(bildirim.veri?.toplamKurus ?? 0))")
                                    .font(.system(size: 22, weight: .black, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Renkler.varis)
                            }
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                            HStack(spacing: 18) {
                                if let g = bildirim.veri?.ehliyetGun {
                                    Label("Ehliyet \(g) gün", systemImage: "person.text.rectangle.fill")
                                }
                                Label("Araba bağlandı", systemImage: "lock.fill")
                            }
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .transition(.opacity)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white.opacity(0.07)))
                    .padding(.horizontal, 4)
                } else if !kurtuldu {
                    Label("Araba bağlandı", systemImage: "lock.fill")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Button(action: kapat) {
                    Text(kurtuldu ? "Yola devam" : "Tamam")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(kurtuldu ? Color.black : Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .renkliCam(Capsule(), renk: kurtuldu ? Renkler.para : Color.white.opacity(0.15))
                }
                .buttonStyle(BasmaStili())
                .opacity(goster ? 1 : 0)
            }
            .padding(24)
            .frame(maxWidth: 420)
            .environment(\.colorScheme, .dark)
        }
        .sensoryFeedback(kurtuldu ? .success : .error, trigger: patlama)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.7)) { goster = true }
            withAnimation(.easeOut(duration: 0.9)) { patlama = true }
            Task {
                for i in 1...max(1, kalemler.count + 1) {
                    try? await Task.sleep(for: .seconds(i == 1 ? 0.55 : 0.4))
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { gorunenKalem = i }
                }
            }
        }
    }
}
