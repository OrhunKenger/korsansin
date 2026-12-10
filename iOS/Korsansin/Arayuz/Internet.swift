import SwiftUI

// İnternet uygulaması (13.12): arama motoru "Bulsana". Korsan durakları haritada yok; burada aranır.
// Sonuçlar durakların siteleri ve ilanları; durak sitesinde sahibi, şartlar ve "Mesaj At".

enum BulsanaRenk {
    static let harfler: [Color] = [
        Color(red: 0.26, green: 0.52, blue: 1.0), Color(red: 1.0, green: 0.30, blue: 0.30),
        Color(red: 1.0, green: 0.76, blue: 0.03), Color(red: 0.26, green: 0.52, blue: 1.0),
        Color(red: 0.20, green: 0.78, blue: 0.40), Color(red: 1.0, green: 0.30, blue: 0.30),
        Color(red: 0.62, green: 0.42, blue: 1.0),
    ]
    static let baglanti = Color(red: 0.55, green: 0.72, blue: 1.0)
    static let site = Color(red: 0.45, green: 0.85, blue: 0.55)
}

struct InternetUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let k: CGFloat
    @State private var sorgu = ""
    @State private var sonuc: AramaSonucu?
    @State private var araniyor = false
    @State private var yol: [Int] = []  // açılan durak siteleri
    @State private var goster = false
    @FocusState private var odak: Bool

    var body: some View {
        NavigationStack(path: $yol) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let sonuc {
                    sonuclar(sonuc)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    anaSayfa
                        .transition(.opacity)
                }
            }
            .safeAreaInset(edge: .top) {
                if sonuc != nil { aramaCubugu(kucuk: true).padding(.horizontal, 14 * k).padding(.bottom, 6 * k) }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: Int.self) { id in
                DurakSitesi(durakId: id, oyun: oyun, harita: harita, k: k)
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: sonuc)
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { goster = true } }
    }

    // MARK: Ana sayfa: logo ve arama kutusu

    private var anaSayfa: some View {
        VStack(spacing: 26 * k) {
            Spacer()
            BulsanaLogo(boy: 46 * k, goster: goster)
            aramaCubugu(kucuk: false)
                .padding(.horizontal, 22 * k)
                .opacity(goster ? 1 : 0)
                .offset(y: goster ? 0 : 20)
            Spacer()
            Spacer()
        }
    }

    private func aramaCubugu(kucuk: Bool) -> some View {
        HStack(spacing: 10 * k) {
            if kucuk {
                Button {
                    withAnimation { sonuc = nil; sorgu = "" }
                } label: {
                    BulsanaLogo(boy: 17 * k, goster: true)
                }
                .buttonStyle(BasmaStili())
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16 * k, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            TextField("", text: $sorgu, prompt: Text("Bulsana'da ara").foregroundColor(.secondary))
                .font(.system(size: 16 * k, weight: .medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($odak)
                .onSubmit { Task { await ara() } }
            if araniyor {
                ProgressView().tint(.white).scaleEffect(0.8)
            } else if !sorgu.isEmpty {
                Button { sorgu = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16 * k)
        .frame(height: (kucuk ? 44 : 52) * k)
        .background(Capsule().fill(Color.white.opacity(0.09)))
        .overlay(Capsule().stroke(odak ? BulsanaRenk.harfler[0].opacity(0.8) : Color.white.opacity(0.12), lineWidth: 1))
        .animation(.easeOut(duration: 0.2), value: odak)
    }

    private func ara() async {
        let s = sorgu.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !araniyor else { return }
        araniyor = true
        defer { araniyor = false }
        do {
            let r = try await Sunucu.internetAra(s)
            odak = false
            withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { sonuc = r }
        } catch {
            oyun.hataGoster(error)
        }
    }

    // MARK: Sonuçlar

    private func sonuclar(_ r: AramaSonucu) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12 * k) {
                if r.sonuclar.isEmpty {
                    VStack(spacing: 10 * k) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 34 * k, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text("Sonuç yok")
                            .font(.system(size: 16 * k, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60 * k)
                }
                ForEach(Array(r.sonuclar.enumerated()), id: \.element.id) { i, s in
                    Button { yol.append(s.durakId) } label: {
                        SonucKarti(sonuc: s, uye: oyun.durum?.durak?.durakId == s.durakId, k: k)
                    }
                    .buttonStyle(BasmaStili())
                    .modifier(SiraliBelir(sira: i))
                }
            }
            .padding(.horizontal, 14 * k)
            .padding(.bottom, 20 * k)
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

/// "Bulsana" yazısı, her harf ayrı renk; açılışta harf harf zıplar.
struct BulsanaLogo: View {
    let boy: CGFloat
    let goster: Bool

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array("Bulsana".enumerated()), id: \.offset) { i, h in
                Text(String(h))
                    .font(.system(size: boy, weight: .black, design: .rounded))
                    .foregroundStyle(BulsanaRenk.harfler[i % BulsanaRenk.harfler.count])
                    .offset(y: goster ? 0 : -boy * 0.6)
                    .opacity(goster ? 1 : 0)
                    .animation(.spring(response: 0.5, dampingFraction: 0.5).delay(Double(i) * 0.05), value: goster)
            }
        }
    }
}

private struct SonucKarti: View {
    let sonuc: AramaSonucu.Sonuc
    let uye: Bool
    let k: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 5 * k) {
            HStack(spacing: 6 * k) {
                Circle().fill(BulsanaRenk.site.opacity(0.25)).frame(width: 18 * k, height: 18 * k)
                    .overlay(Image(systemName: "car.fill").font(.system(size: 9 * k, weight: .bold)).foregroundStyle(BulsanaRenk.site))
                Text(sonuc.site)
                    .font(.system(size: 12 * k, weight: .medium))
                    .foregroundStyle(BulsanaRenk.site)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if uye {
                    Text("Üyesin")
                        .font(.system(size: 10.5 * k, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 7 * k)
                        .padding(.vertical, 2 * k)
                        .background(Capsule().fill(Renkler.ana))
                }
            }
            Text(sonuc.baslik)
                .font(.system(size: 16.5 * k, weight: .bold))
                .foregroundStyle(BulsanaRenk.baglanti)
                .multilineTextAlignment(.leading)
            Text(sonuc.ozet)
                .font(.system(size: 13 * k))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14 * k)
        .background(RoundedRectangle(cornerRadius: 18 * k, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

private struct SiraliBelir: ViewModifier {
    let sira: Int
    @State private var goster = false
    func body(content: Content) -> some View {
        content
            .opacity(goster ? 1 : 0)
            .offset(y: goster ? 0 : 18)
            .onAppear {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.82).delay(Double(min(sira, 10)) * 0.045)) { goster = true }
            }
    }
}

// MARK: - Durak sitesi

struct DurakSitesi: View {
    let durakId: Int
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let k: CGFloat
    @State private var sayfa: DurakSayfasi?
    @State private var goster = false
    @Environment(\.dismiss) private var geri

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let s = sayfa {
                ScrollView {
                    VStack(spacing: 16 * k) {
                        kapak(s)
                        sahipKarti(s)
                        ilanKarti(s)
                        sartlar(s)
                        mesajTusu(s)
                    }
                    .padding(.horizontal, 14 * k)
                    .padding(.bottom, 24 * k)
                }
            } else {
                ProgressView().tint(.white)
            }
        }
        .safeAreaInset(edge: .top) { adresCubugu }
        .navigationBarHidden(true)
        .task {
            do {
                sayfa = try await Sunucu.durak(durakId)
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { goster = true }
            } catch {
                oyun.hataGoster(error)
            }
        }
    }

    private var adresCubugu: some View {
        HStack(spacing: 10 * k) {
            Button { geri() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16 * k, weight: .bold))
                    .frame(width: 34 * k, height: 34 * k)
            }
            .buttonStyle(BasmaStili())
            HStack(spacing: 6 * k) {
                Image(systemName: "lock.fill").font(.system(size: 11 * k, weight: .bold))
                Text(sayfa?.site ?? "")
                    .font(.system(size: 13.5 * k, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 34 * k)
            .background(Capsule().fill(Color.white.opacity(0.09)))
            Color.clear.frame(width: 34 * k, height: 34 * k)
        }
        .padding(.horizontal, 12 * k)
        .padding(.bottom, 6 * k)
        .background(Color.black)
    }

    // MARK: Bölümler

    private func kapak(_ s: DurakSayfasi) -> some View {
        VStack(spacing: 6 * k) {
            ZStack {
                RoundedRectangle(cornerRadius: 22 * k, style: .continuous)
                    .fill(LinearGradient(colors: [Renkler.ana, Color(red: 0.95, green: 0.45, blue: 0.05)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 70 * k, height: 70 * k)
                    .shadow(color: Renkler.ana.opacity(0.5), radius: 16 * k)
                Image(systemName: "car.rear.fill")
                    .font(.system(size: 30 * k, weight: .bold))
                    .foregroundStyle(.black.opacity(0.85))
            }
            .scaleEffect(goster ? 1 : 0.5)
            .padding(.top, 10 * k)
            Text(s.ad)
                .font(.system(size: 26 * k, weight: .black, design: .rounded))
            Text("\(s.semt) · \(s.ilce)")
                .font(.system(size: 14 * k, weight: .semibold))
                .foregroundStyle(.secondary)
            if s.uye {
                Label("Üyesin", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 13 * k, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12 * k)
                    .padding(.vertical, 5 * k)
                    .background(Capsule().fill(Renkler.ana))
                    .padding(.top, 4 * k)
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(SiraliBelir(sira: 0))
    }

    private func sahipKarti(_ s: DurakSayfasi) -> some View {
        HStack(alignment: .top, spacing: 14 * k) {
            YuzResmi(adres: s.sahip.yuz, ad: s.sahip.lakap, boyut: 66 * k)
            VStack(alignment: .leading, spacing: 5 * k) {
                Text(s.sahip.lakap)
                    .font(.system(size: 18 * k, weight: .heavy, design: .rounded))
                Text(s.sahip.ad)
                    .font(.system(size: 13 * k, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6 * k) {
                    Etiket(metin: "\(s.sahip.yas) yaş", k: k)
                    Etiket(metin: s.sahip.memleket, k: k)
                    Etiket(metin: s.sahip.kisilikAdi, k: k, vurgu: true)
                }
                Text(s.sahip.gecmis)
                    .font(.system(size: 13.5 * k))
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2 * k)
            }
            Spacer(minLength: 0)
        }
        .siteKarti(k)
        .modifier(SiraliBelir(sira: 1))
    }

    private func ilanKarti(_ s: DurakSayfasi) -> some View {
        HStack(alignment: .top, spacing: 10 * k) {
            Image(systemName: "quote.opening")
                .font(.system(size: 16 * k, weight: .black))
                .foregroundStyle(Renkler.ana)
            Text(s.ilan)
                .font(.system(size: 15 * k, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .siteKarti(k)
        .modifier(SiraliBelir(sira: 2))
    }

    private func sartlar(_ s: DurakSayfasi) -> some View {
        VStack(spacing: 12 * k) {
            if s.kirasiz {
                SartSatiri(ad: "Kira", k: k) {
                    Text("Yok").font(.system(size: 16 * k, weight: .heavy, design: .rounded)).foregroundStyle(Renkler.para)
                }
            } else {
                ForEach(s.kiralar) { kira in
                    SartSatiri(ad: "\(kira.ad) kira", k: k) {
                        Text(Bicim.para(kira.kurus))
                            .font(.system(size: 16 * k, weight: .heavy, design: .rounded).monospacedDigit())
                    }
                }
            }
            SartSatiri(ad: "Komisyon", k: k) {
                Text("%\(Int((s.komisyon * 100).rounded()))")
                    .font(.system(size: 16 * k, weight: .heavy, design: .rounded).monospacedDigit())
            }
            Divider().overlay(.white.opacity(0.12))
            SartSatiri(ad: "Yolcu yoğunluğu", k: k) { Noktalar(sayi: s.yogunluk, toplam: 5, renk: Renkler.ana, k: k) }
            SartSatiri(ad: "Çevirme haberi", k: k) { Noktalar(sayi: s.buyukluk, toplam: 3, renk: PolisRenk.mavi, k: k) }
            SartSatiri(ad: "Güvenilirlik", k: k) { Noktalar(sayi: s.guvenilirlik, toplam: 5, renk: Renkler.para, k: k) }
            if let b = s.enAzOnurBolge {
                let yetiyor = (oyun.durum?.onur?.deger ?? 0) >= (s.enAzOnur ?? -100)
                SartSatiri(ad: "En az onur", k: k) {
                    HStack(spacing: 5 * k) {
                        Image(systemName: yetiyor ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(yetiyor ? Renkler.para : Renkler.varis)
                        Text(b).font(.system(size: 15 * k, weight: .heavy, design: .rounded))
                    }
                }
            }
        }
        .siteKarti(k)
        .modifier(SiraliBelir(sira: 3))
    }

    private func mesajTusu(_ s: DurakSayfasi) -> some View {
        Button {
            harita.mesajDurakId = s.id
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { harita.telefonUygulamasi = "Mesajlar" }
        } label: {
            Label("Mesaj At", systemImage: "bubble.left.fill")
                .font(.system(size: 18 * k, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 54 * k)
                .renkliCam(Capsule(), renk: Renkler.ana)
        }
        .buttonStyle(BasmaStili())
        .modifier(SiraliBelir(sira: 4))
    }
}

private struct Etiket: View {
    let metin: String
    let k: CGFloat
    var vurgu = false
    var body: some View {
        Text(metin)
            .font(.system(size: 11 * k, weight: .bold, design: .rounded))
            .foregroundStyle(vurgu ? Renkler.ana : Color.white.opacity(0.75))
            .padding(.horizontal, 8 * k)
            .padding(.vertical, 3 * k)
            .background(Capsule().fill(vurgu ? Renkler.ana.opacity(0.16) : Color.white.opacity(0.08)))
            .lineLimit(1)
    }
}

private struct SartSatiri<Deger: View>: View {
    let ad: String
    let k: CGFloat
    @ViewBuilder let deger: () -> Deger
    var body: some View {
        HStack {
            Text(ad)
                .font(.system(size: 14.5 * k, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            deger()
        }
    }
}

/// Dolu/boş noktalar (yoğunluk, haber gücü, güvenilirlik).
struct Noktalar: View {
    let sayi: Int
    let toplam: Int
    let renk: Color
    let k: CGFloat
    @State private var goster = false
    var body: some View {
        HStack(spacing: 4 * k) {
            ForEach(0..<toplam, id: \.self) { i in
                Circle()
                    .fill(i < sayi ? renk : Color.white.opacity(0.14))
                    .frame(width: 9 * k, height: 9 * k)
                    .scaleEffect(goster || i >= sayi ? 1 : 0.2)
                    .animation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.2 + Double(i) * 0.06), value: goster)
            }
        }
        .onAppear { goster = true }
    }
}

private extension View {
    func siteKarti(_ k: CGFloat) -> some View {
        self
            .padding(16 * k)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22 * k, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 22 * k, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}
