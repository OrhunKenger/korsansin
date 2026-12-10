import SwiftUI

// Mesajlar uygulaması (13.12): durak sahipleriyle sohbetler. Durağın haberleri (çevirme, huzur gecesi,
// kira uyarısı) buraya mesaj olarak düşer. Sohbette yazı yok; alttaki hazır cevaplarla konuşulur.

struct MesajlarUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let k: CGFloat
    @State private var liste: SohbetListesi?
    @State private var yol: [Int] = []

    var body: some View {
        NavigationStack(path: $yol) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text("Mesajlar")
                        .font(.system(size: 32 * k, weight: .black, design: .rounded))
                        .padding(.horizontal, 18 * k)
                        .padding(.bottom, 8 * k)
                    if let liste {
                        if liste.sohbetler.isEmpty {
                            VStack(spacing: 10 * k) {
                                Image(systemName: "bubble.left.and.bubble.right")
                                    .font(.system(size: 38 * k, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text("Mesaj yok")
                                    .font(.system(size: 16 * k, weight: .bold, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80 * k)
                        }
                        ForEach(Array(liste.sohbetler.enumerated()), id: \.element.id) { i, s in
                            Button { yol.append(s.durakId) } label: { SohbetSatiri(sohbet: s, k: k) }
                                .buttonStyle(BasmaStili())
                                .modifier(MesajBelir(sira: i))
                        }
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 80 * k)
                    }
                }
                .padding(.top, 6 * k)
            }
            .background(Color.black)
            .navigationBarHidden(true)
            .navigationDestination(for: Int.self) { id in
                SohbetGorunumu(durakId: id, oyun: oyun, k: k)
            }
        }
        .environment(\.colorScheme, .dark)
        .task { await yukle() }
        .onAppear { dogrudanAc() }
        .onChange(of: harita.mesajDurakId) { _, _ in dogrudanAc() }
        .onChange(of: oyun.durum?.okunmamisMesaj) { _, _ in Task { await yukle() } }
        .onChange(of: yol) { _, yeni in if yeni.isEmpty { Task { await yukle() } } }
    }

    private func yukle() async {
        if let l = try? await Sunucu.mesajlar() {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { liste = l }
        }
    }

    /// İnternetteki "Mesaj At" ya da bildirim: o sohbet doğrudan açılır.
    private func dogrudanAc() {
        guard let id = harita.mesajDurakId else { return }
        harita.mesajDurakId = nil
        yol = [id]
    }
}

private struct SohbetSatiri: View {
    let sohbet: SohbetListesi.Sohbet
    let k: CGFloat

    var body: some View {
        HStack(spacing: 12 * k) {
            YuzResmi(adres: sohbet.yuz, ad: sohbet.lakap, boyut: 52 * k)
                .overlay(alignment: .bottomTrailing) {
                    if sohbet.uye {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 15 * k, weight: .bold))
                            .foregroundStyle(Renkler.ana)
                            .background(Circle().fill(.black).padding(2 * k))
                    }
                }
            VStack(alignment: .leading, spacing: 3 * k) {
                HStack {
                    Text(sohbet.lakap)
                        .font(.system(size: 16 * k, weight: sohbet.okunmamis > 0 ? .heavy : .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4 * k)
                    Text(sohbet.durak)
                        .font(.system(size: 12 * k, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(alignment: .top) {
                    Text(sohbet.sonMesaj)
                        .font(.system(size: 14 * k))
                        .foregroundStyle(sohbet.okunmamis > 0 ? Color.white : Color.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4 * k)
                    if sohbet.okunmamis > 0 {
                        Text("\(sohbet.okunmamis)")
                            .font(.system(size: 12 * k, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(minWidth: 20 * k, minHeight: 20 * k)
                            .background(Capsule().fill(Color(red: 0.22, green: 0.84, blue: 0.78)))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
        }
        .padding(.horizontal, 16 * k)
        .padding(.vertical, 10 * k)
        .contentShape(Rectangle())
    }
}

private struct MesajBelir: ViewModifier {
    let sira: Int
    @State private var goster = false
    func body(content: Content) -> some View {
        content
            .opacity(goster ? 1 : 0)
            .offset(x: goster ? 0 : -24)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.82).delay(Double(min(sira, 10)) * 0.04)) { goster = true }
            }
    }
}

// MARK: - Sohbet

struct SohbetGorunumu: View {
    let durakId: Int
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var dizi: SohbetDizisi?
    @State private var bekleyen: String?  // gönderilen hazır cevap (sunucu dönene kadar)
    @State private var yaziyor = false
    @State private var katilAcik = false
    @Environment(\.dismiss) private var geri

    var body: some View {
        VStack(spacing: 0) {
            ust
            ScrollViewReader { kaydir in
                ScrollView {
                    LazyVStack(spacing: 6 * k) {
                        if let d = dizi { UyelikKarti(dizi: d, oyun: oyun, k: k).padding(.bottom, 8 * k) }
                        ForEach(dizi?.mesajlar ?? []) { m in
                            Balon(metin: m.metin, benim: m.benim, k: k)
                                .id(m.id)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.6, anchor: m.benim ? .bottomTrailing : .bottomLeading)
                                        .combined(with: .opacity),
                                    removal: .opacity))
                        }
                        if let b = bekleyen {
                            Balon(metin: b, benim: true, k: k)
                                .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
                        }
                        if yaziyor {
                            YaziyorBalonu(k: k)
                                .transition(.scale(scale: 0.5, anchor: .bottomLeading).combined(with: .opacity))
                        }
                        Color.clear.frame(height: 1).id("son")
                    }
                    .padding(.horizontal, 12 * k)
                    .padding(.vertical, 10 * k)
                }
                .onChange(of: dizi?.mesajlar.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.3)) { kaydir.scrollTo("son", anchor: .bottom) }
                }
                .onChange(of: yaziyor) { _, _ in
                    withAnimation(.easeOut(duration: 0.3)) { kaydir.scrollTo("son", anchor: .bottom) }
                }
            }
            cevaplar
        }
        .background(Color.black)
        .navigationBarHidden(true)
        .task { await yukle() }
        .onChange(of: oyun.durum?.okunmamisMesaj) { _, yeni in
            if (yeni ?? 0) > 0, !yaziyor { Task { await yukle() } }
        }
    }

    // MARK: Üst: geri, yüz, lakap

    private var ust: some View {
        HStack(spacing: 10 * k) {
            Button { geri() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18 * k, weight: .bold))
                    .frame(width: 36 * k, height: 36 * k)
            }
            .buttonStyle(BasmaStili())
            YuzResmi(adres: dizi?.durak.sahip.yuz, ad: dizi?.durak.sahip.lakap ?? " ", boyut: 38 * k)
            VStack(alignment: .leading, spacing: 1 * k) {
                Text(dizi?.durak.sahip.lakap ?? "")
                    .font(.system(size: 16 * k, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                Text(yaziyor ? "yazıyor…" : (dizi?.durak.ad ?? ""))
                    .font(.system(size: 12 * k, weight: .medium))
                    .foregroundStyle(yaziyor ? Color(red: 0.22, green: 0.84, blue: 0.78) : Color.secondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10 * k)
        .padding(.bottom, 8 * k)
        .background(Color.black)
        .overlay(alignment: .bottom) { Divider().overlay(.white.opacity(0.1)) }
        .animation(.easeOut(duration: 0.2), value: yaziyor)
    }

    // MARK: Hazır cevaplar

    @ViewBuilder private var cevaplar: some View {
        if let d = dizi {
            let katil = d.eylemler.filter { $0.id == "katil" && $0.periyot != nil }
            let digerleri = d.eylemler.filter { !($0.id == "katil" && $0.periyot != nil) }
            VStack(spacing: 8 * k) {
                if katilAcik {
                    HStack(spacing: 8 * k) {
                        ForEach(katil, id: \.self) { e in
                            Button { gonder(e) } label: { KatilTusu(eylem: e, ad: periyotAdi(d, e.periyot), k: k) }
                                .buttonStyle(BasmaStili())
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8 * k) {
                        if !katil.isEmpty {
                            CevapTusu(metin: "Katılmak istiyorum", simge: katilAcik ? "chevron.down" : "chevron.up",
                                      vurgu: true, k: k) {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { katilAcik.toggle() }
                            }
                        }
                        ForEach(digerleri, id: \.self) { e in
                            CevapTusu(metin: e.metin, simge: nil, vurgu: e.id == "katil",
                                      fiyat: e.id == "uzat" ? e.kurus : nil, k: k) { gonder(e) }
                        }
                    }
                    .padding(.horizontal, 12 * k)
                }
            }
            .padding(.vertical, 10 * k)
            .background(Color.white.opacity(0.04))
            .disabled(yaziyor)
            .opacity(yaziyor ? 0.5 : 1)
            .animation(.easeOut(duration: 0.2), value: yaziyor)
        }
    }

    private func periyotAdi(_ d: SohbetDizisi, _ p: String?) -> String {
        d.durak.kiralar.first { $0.id == p }?.ad ?? (p ?? "")
    }

    /// Oyuncunun balonu: sunucunun yazacağı metnin aynısı (cevap gelince balon değişmesin).
    private func oyuncuMetni(_ e: SohbetDizisi.Eylem) -> String {
        let ad = dizi.map { periyotAdi($0, e.periyot) }?.lowercased(with: Locale(identifier: "tr_TR")) ?? ""
        switch e.id {
        case "sartlar": return "Şartlar ne?"
        case "katil": return e.periyot == nil ? "Katılmak istiyorum." : "Katılmak istiyorum, \(ad) olsun."
        case "uzat": return "Kiramı \(ad) uzatalım."
        case "ayril": return "Ayrılmak istiyorum."
        default: return e.metin
        }
    }

    private func yukle() async {
        do {
            let yeni = try await Sunucu.mesajDizisi(durakId)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { dizi = yeni }
        } catch {
            oyun.hataGoster(error)
        }
    }

    /// Hazır cevap: önce oyuncunun balonu, sonra "yazıyor", sonra sahibin cevabı.
    private func gonder(_ e: SohbetDizisi.Eylem) {
        guard !yaziyor else { return }
        let metin = oyuncuMetni(e)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            bekleyen = metin
            katilAcik = false
        }
        Task {
            try? await Task.sleep(for: .seconds(0.35))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { yaziyor = true }
            let bas = Date()
            do {
                let yeni = try await Sunucu.durakEylem(durakId: durakId, eylem: e.id, periyot: e.periyot)
                let kalan = 1.1 - Date().timeIntervalSince(bas)
                if kalan > 0 { try? await Task.sleep(for: .seconds(kalan)) }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
                    yaziyor = false
                    bekleyen = nil
                    dizi = yeni
                }
                if e.id != "sartlar" { await oyun.yenile() }  // para ve üyelik değişmiş olabilir
            } catch {
                withAnimation { yaziyor = false; bekleyen = nil }
                oyun.hataGoster(error)
            }
        }
    }
}

/// Sohbetin başında: üyelik (bitişe kalan) ya da başka durağa üyelik.
private struct UyelikKarti: View {
    let dizi: SohbetDizisi
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat

    var body: some View {
        if let u = dizi.uyelik {
            HStack(spacing: 8 * k) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Renkler.ana)
                Text("Üyesin")
                    .font(.system(size: 13 * k, weight: .heavy, design: .rounded))
                if let b = u.bitis {
                    Text("·").foregroundStyle(.secondary)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let dk = max(0, b.timeIntervalSince(oyun.sunucuSimdi)) * (oyun.durum?.zaman.hiz ?? 60) / 60
                        Text(Bicim.sure(dk))
                            .font(.system(size: 13 * k, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Text("·").foregroundStyle(.secondary)
                Text("%\(Int((dizi.durak.komisyon * 100).rounded())) komisyon")
                    .font(.system(size: 13 * k, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14 * k)
            .padding(.vertical, 8 * k)
            .background(Capsule().fill(Renkler.ana.opacity(0.12)))
            .overlay(Capsule().stroke(Renkler.ana.opacity(0.35), lineWidth: 1))
        } else if let b = dizi.baskaDurak {
            Label("\(b) üyesisin", systemImage: "info.circle.fill")
                .font(.system(size: 12.5 * k, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14 * k)
                .padding(.vertical, 7 * k)
                .background(Capsule().fill(Color.white.opacity(0.07)))
        }
    }
}

private struct Balon: View {
    let metin: String
    let benim: Bool
    let k: CGFloat

    var body: some View {
        HStack {
            if benim { Spacer(minLength: 50 * k) }
            Text(metin)
                .font(.system(size: 15.5 * k))
                .foregroundStyle(benim ? Color.black : Color.white)
                .padding(.horizontal, 14 * k)
                .padding(.vertical, 9 * k)
                .background(
                    RoundedRectangle(cornerRadius: 19 * k, style: .continuous)
                        .fill(benim ? AnyShapeStyle(Renkler.ana.gradient) : AnyShapeStyle(Color.white.opacity(0.13)))
                )
                .fixedSize(horizontal: false, vertical: true)
            if !benim { Spacer(minLength: 50 * k) }
        }
    }
}

/// "Yazıyor": üç nokta sırayla zıplar.
private struct YaziyorBalonu: View {
    let k: CGFloat
    var body: some View {
        HStack {
            TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(spacing: 5 * k) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(Color.white.opacity(0.7))
                            .frame(width: 8 * k, height: 8 * k)
                            .offset(y: -4 * k * max(0, sin(t * 7 - Double(i) * 0.9)))
                    }
                }
            }
            .padding(.horizontal, 16 * k)
            .padding(.vertical, 13 * k)
            .background(RoundedRectangle(cornerRadius: 19 * k, style: .continuous).fill(Color.white.opacity(0.13)))
            Spacer()
        }
    }
}

private struct CevapTusu: View {
    let metin: String
    let simge: String?
    var vurgu = false
    var fiyat: Int? = nil
    let k: CGFloat
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 6 * k) {
                Text(metin)
                if let fiyat {
                    Text(Bicim.para(fiyat))
                        .monospacedDigit()
                        .foregroundStyle(vurgu ? Color.black.opacity(0.65) : Color.secondary)
                }
                if let simge { Image(systemName: simge).font(.system(size: 11 * k, weight: .heavy)) }
            }
            .font(.system(size: 14.5 * k, weight: .bold, design: .rounded))
            .foregroundStyle(vurgu ? Color.black : Color.white)
            .padding(.horizontal, 14 * k)
            .frame(height: 38 * k)
            .background(Capsule().fill(vurgu ? AnyShapeStyle(Renkler.ana) : AnyShapeStyle(Color.white.opacity(0.1))))
            .overlay(Capsule().stroke(Color.white.opacity(vurgu ? 0 : 0.14), lineWidth: 1))
        }
        .buttonStyle(BasmaStili())
    }
}

/// Katılma seçeneği: Günlük / Haftalık / Aylık ve fiyatı.
private struct KatilTusu: View {
    let eylem: SohbetDizisi.Eylem
    let ad: String
    let k: CGFloat

    var body: some View {
        VStack(spacing: 3 * k) {
            Text(ad)
                .font(.system(size: 14 * k, weight: .heavy, design: .rounded))
            Text(Bicim.para(eylem.kurus ?? 0))
                .font(.system(size: 13 * k, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.black.opacity(0.65))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity)
        .frame(height: 54 * k)
        .background(RoundedRectangle(cornerRadius: 16 * k, style: .continuous).fill(Renkler.ana))
    }
}
