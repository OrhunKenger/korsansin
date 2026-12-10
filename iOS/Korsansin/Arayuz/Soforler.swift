import SwiftUI

// MARK: - Ortak parçalar

/// Şoförün yüzü: görsel inene kadar (ya da hiç yoksa) baş harf.
struct YuzResmi: View {
    let adres: String?
    let ad: String
    let boyut: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Renkler.ana, Color(red: 1.0, green: 0.55, blue: 0.0)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(String(ad.prefix(1)))
                .font(.system(size: boyut * 0.42, weight: .black, design: .rounded))
                .foregroundStyle(.black.opacity(0.8))
            if let adres, let url = URL(string: adres) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.3))) { faz in
                    if let resim = faz.image {
                        resim.resizable().scaledToFill().transition(.opacity)
                    }
                }
            }
        }
        .frame(width: boyut, height: boyut)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white.opacity(0.18), lineWidth: 1))
    }
}

/// Özellik etiketi: iyi yeşil, kötü kırmızı, ikisi arası gri.
struct OzellikCipi: View {
    let ozellik: String
    var k: CGFloat = 1

    private var renk: Color {
        switch Ozellik.tur(ozellik) {
        case .iyi: return Renkler.para
        case .kotu: return Renkler.varis
        case .notr: return Color(white: 0.65)
        }
    }

    var body: some View {
        HStack(spacing: 4 * k) {
            Image(systemName: Ozellik.simge(ozellik)).font(.system(size: 10 * k, weight: .bold))
            Text(Ozellik.ad(ozellik)).font(.system(size: 11.5 * k, weight: .bold))
        }
        .foregroundStyle(renk)
        .padding(.horizontal, 8 * k)
        .padding(.vertical, 4.5 * k)
        .background(Capsule().fill(renk.opacity(0.16)))
        .overlay(Capsule().stroke(renk.opacity(0.35), lineWidth: 1))
    }
}

/// Satıra sığmayanı alt satıra geçiren dizilim (özellik etiketleri).
struct AkisDuzeni: Layout {
    var bosluk: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let genislik = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, satir: CGFloat = 0, enGenis: CGFloat = 0
        for v in subviews {
            let b = v.sizeThatFits(.unspecified)
            if x > 0, x + b.width > genislik {
                x = 0
                y += satir + bosluk
                satir = 0
            }
            x += b.width + bosluk
            satir = max(satir, b.height)
            enGenis = max(enGenis, x - bosluk)
        }
        return CGSize(width: proposal.width ?? enGenis, height: y + satir)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, satir: CGFloat = 0
        for v in subviews {
            let b = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + b.width > bounds.maxX {
                x = bounds.minX
                y += satir + bosluk
                satir = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(b))
            x += b.width + bosluk
            satir = max(satir, b.height)
        }
    }
}

struct OzellikListesi: View {
    let ozellikler: [String]
    var k: CGFloat = 1

    var body: some View {
        AkisDuzeni(bosluk: 6 * k) {
            ForEach(ozellikler, id: \.self) { OzellikCipi(ozellik: $0, k: k) }
        }
    }
}

/// Maaşlı: günlük maaş ve piyasaya göre farkı; ortak: kazançtaki payı.
struct IsTuruRozeti: View {
    let maasli: Bool
    let maasKurus: Int
    let piyasa: Int?
    let soforPayi: Double?
    var k: CGFloat = 1

    var body: some View {
        HStack(spacing: 6 * k) {
            Text(maasli ? "Maaşlı" : "Ortak")
                .font(.system(size: 11 * k, weight: .heavy))
                .foregroundStyle(.black)
                .padding(.horizontal, 7 * k)
                .padding(.vertical, 3 * k)
                .background(Capsule().fill(maasli ? Color(red: 0.45, green: 0.75, blue: 1.0) : Color.orange))
            if maasli {
                Text("\(Bicim.para(maasKurus))/gün")
                    .font(.system(size: 14 * k, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                if let piyasa, piyasa > 0 {
                    let fark = Int((Double(maasKurus) / Double(piyasa) * 100 - 100).rounded())
                    if fark != 0 {
                        Text(verbatim: fark > 0 ? "+%\(fark)" : "−%\(-fark)")
                            .font(.system(size: 11 * k, weight: .bold))
                            .foregroundStyle(fark > 0 ? Color.orange : Renkler.para)
                    }
                }
            } else if let soforPayi {
                Text(verbatim: "Şoföre %\(Int((soforPayi * 100).rounded()))")
                    .font(.system(size: 12.5 * k, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }
}

enum SoforMetni {
    static func ayrilma(_ neden: String?) -> String {
        ["maas_odenmedi": "Maaş ödenemedi", "zam_reddedildi": "Zam reddedildi",
         "cikarildi": "İşten çıkarıldı"][neden ?? ""] ?? "Ayrıldı"
    }

    static func deneyim(_ yil: Int) -> String { yil == 0 ? "Deneyimsiz" : "\(yil) yıllık şoför" }
}

extension OyunDeposu {
    /// Oyun günü (1'den) → "10 Aralık"
    func gunTarihi(_ gun: Int) -> String {
        saat(Double((gun - 1) * 1440)).tarih.split(separator: " ").prefix(2).joined(separator: " ")
    }

    /// Oyuncu kendi arabasını şu an değiştirebilir mi (yolculukta ya da şubeye giderken olmaz).
    var arabaDegisebilir: Bool {
        guard let d = durum else { return false }
        return d.gidis == nil && (d.yolculuk == nil || d.yolculuk?.durum == "teklif")
    }
}

/// Kart tuşu: dolu (vurgu) ya da cam.
struct KartTusuEtiketi: View {
    let baslik: String
    let simge: String
    var vurgu = false
    var renk: Color = Renkler.ana
    var k: CGFloat = 1

    var body: some View {
        Label(baslik, systemImage: simge)
            .font(.system(size: 13.5 * k, weight: .bold, design: .rounded))
            .foregroundStyle(vurgu ? Color.black : Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .frame(height: 40 * k)
            .background(Capsule().fill(vurgu ? AnyShapeStyle(renk) : AnyShapeStyle(Color.white.opacity(0.12))))
    }
}

struct KartTusu: View {
    let baslik: String
    let simge: String
    var vurgu = false
    var renk: Color = Renkler.ana
    var acik = true
    var k: CGFloat = 1
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            KartTusuEtiketi(baslik: baslik, simge: simge, vurgu: vurgu, renk: renk, k: k)
        }
        .buttonStyle(BasmaStili())
        .disabled(!acik)
        .opacity(acik ? 1 : 0.45)
    }
}

// MARK: - Haritada filo arabası kartı

/// Şoförlü ya da boştaki arabaya dokununca: şoför, ne yaptığı, bugünkü kazancı.
struct FiloKarti: View {
    let arac: Kiralama
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let kapat: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let s = arac.sofor {
                    YuzResmi(adres: s.yuz, ad: s.ad, boyut: 52)
                } else {
                    ZStack {
                        Circle().fill(Color(white: 0.3))
                        Image(systemName: "parkingsign").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                    }
                    .frame(width: 52, height: 52)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(arac.sofor?.ad ?? "Boşta")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    Text("\(arac.model.ad) · \(arac.renkAdi)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(action: kapat) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(.thinMaterial, in: Circle())
                }
            }

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
                let d = FiloDurumu(arac: arac, an: an)
                Label(d.metin, systemImage: d.simge)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(d.renk)
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }

            if let b = arac.bugun {
                HStack {
                    Text("Bugün")
                    Spacer()
                    Text("\(b.yolculuk) yolculuk · \(Bicim.para(b.gelir))")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .animation(.snappy, value: b)
            }

            if let s = arac.sofor, !s.ozellikler.isEmpty {
                OzellikListesi(ozellikler: s.ozellikler)
            }

            HStack(spacing: 8) {
                KartTusu(baslik: "Git", simge: "location.fill") { harita.filoyaGit?(arac.id) }
                if arac.bosta {
                    KartTusu(baslik: "Ben süreyim", simge: "steeringwheel", vurgu: true,
                             acik: oyun.arabaDegisebilir && !oyun.isleniyor) {
                        Task { if await oyun.arabayaGec(arac.id) { kapat() } }
                    }
                    if let bekleyenler = oyun.durum?.bekleyenSoforler, !bekleyenler.isEmpty {
                        Menu {
                            ForEach(bekleyenler) { s in
                                Button(s.ad) { Task { await oyun.soforAta(s.id, kiralamaId: arac.id) } }
                            }
                        } label: {
                            KartTusuEtiketi(baslik: "Şoför ata", simge: "person.badge.plus")
                        }
                    }
                }
            }
        }
        .padding(16)
        .cam(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// Filo arabasının o anki işi.
struct FiloDurumu {
    let metin: String
    let simge: String
    let renk: Color

    init(arac: Kiralama, an: Date) {
        if arac.bosta {
            metin = "Boşta bekliyor"
            simge = "parkingsign"
            renk = Color.secondary
        } else if let y = arac.yolculuk, an < y.bitisAn {
            if an < y.alisAn {
                metin = "\(y.yolcuAdi) yolcusuna gidiyor"
                simge = "figure.wave"
                renk = Renkler.alis
            } else {
                let varis = y.varis.ad.isEmpty ? "" : " · \(y.varis.ad)"
                metin = "\(y.yolcuAdi) ile yolda\(varis)"
                simge = "car.fill"
                renk = Color(red: 0.38, green: 0.68, blue: 1.0)
            }
        } else {
            metin = "Yolcu bekliyor"
            simge = "hourglass"
            renk = Color.secondary
        }
    }
}

// MARK: - Gün sonu raporu

struct GunSonuKarti: View {
    let rapor: GunRaporu
    @ObservedObject var oyun: OyunDeposu
    @State private var goster = false

    private var gunMetni: String {
        guard let ilk = rapor.gunler.first, let son = rapor.gunler.last else { return "" }
        return ilk == son ? oyun.gunTarihi(ilk) : "\(oyun.gunTarihi(ilk)) – \(oyun.gunTarihi(son))"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text("Gün sonu").font(.system(size: 26, weight: .black, design: .rounded))
                    Text(gunMetni).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(rapor.satirlar.enumerated()), id: \.element.id) { i, s in
                            satir(s)
                                .opacity(goster ? 1 : 0)
                                .offset(y: goster ? 0 : 14)
                                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.12 + Double(i) * 0.07),
                                           value: goster)
                        }
                    }
                }
                .frame(maxHeight: 320)
                .scrollBounceBehavior(.basedOnSize)

                HStack(alignment: .firstTextBaseline) {
                    Text("Bize kalan").font(.headline)
                    Spacer()
                    Text(Bicim.para(rapor.toplamBizim))
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(rapor.toplamBizim >= 0 ? Renkler.para : Renkler.varis)
                        .scaleEffect(goster ? 1 : 0.6)
                        .animation(.spring(response: 0.55, dampingFraction: 0.6).delay(0.3), value: goster)
                }

                AnaTus(baslik: "Tamam", acik: !oyun.isleniyor) {
                    Task { await oyun.raporGoruldu() }
                }
            }
            .padding(20)
            .frame(maxWidth: 400)
            .cam(RoundedRectangle(cornerRadius: 32, style: .continuous))
            .padding(18)
        }
        .onAppear { goster = true }
        .sensoryFeedback(.success, trigger: goster)
    }

    private func satir(_ s: GunRaporu.Satir) -> some View {
        let sofor = oyun.durum?.soforListesi.first { $0.id == s.soforId }
        return HStack(spacing: 12) {
            YuzResmi(adres: sofor?.yuz, ad: s.ad, boyut: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.ad).font(.system(size: 15, weight: .bold, design: .rounded)).lineLimit(1)
                if let a = s.ayrildi {
                    Text(SoforMetni.ayrilma(a)).font(.caption.weight(.bold)).foregroundStyle(Renkler.varis)
                } else {
                    Text("Kazanç \(Bicim.para(s.gelir))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Bicim.para(s.bizim))
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(s.bizim >= 0 ? Renkler.para : Renkler.varis)
                Text("Şoföre \(Bicim.para(s.sofor))").font(.caption2).foregroundStyle(.secondary)
            }
            .monospacedDigit()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))
    }
}

// MARK: - İş İlanı uygulaması

struct IsIlaniUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var sekme = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $sekme) {
                    Text("İş arayanlar").tag(0)
                    Text("İlanım").tag(1)
                    Text("Şoförlerim").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12 * k)
                .padding(.bottom, 6 * k)

                Group {
                    switch sekme {
                    case 0: IsArayanlarSekmesi(oyun: oyun, k: k)
                    case 1: IlanSekmesi(oyun: oyun, k: k)
                    default: SoforlerimSekmesi(oyun: oyun, k: k)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: sekme)
            }
            .background(Color.black)
            .navigationTitle("İş İlanı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.selection, trigger: sekme)
    }
}

/// O günün iş arayanları; gün dönünce liste yenilenir.
struct IsArayanlarSekmesi: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var liste: AdayListesi?
    @State private var hata: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12 * k) {
                if let liste {
                    HStack {
                        Text("\(liste.adaylar.count) kişi")
                            .font(.system(size: 20 * k, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Spacer()
                        Text("Piyasa \(Bicim.para(liste.piyasaMaasiKurus))/gün")
                            .font(.system(size: 12 * k, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(liste.adaylar.enumerated()), id: \.element.id) { i, a in
                        AdayKarti(aday: a, piyasa: liste.piyasaMaasiKurus, bizimPay: liste.bizimPay, oyun: oyun, k: k) {
                            await yukle()
                        }
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .scale(scale: 0.85).combined(with: .opacity)))
                        .animation(.spring(response: 0.5, dampingFraction: 0.82).delay(Double(min(i, 8)) * 0.04),
                                   value: liste.adaylar.count)
                    }
                } else if let hata {
                    Text(hata).font(.system(size: 13 * k)).foregroundStyle(.secondary).padding(.top, 30 * k)
                } else {
                    ProgressView().tint(.white).padding(.top, 40 * k)
                }
            }
            .padding(12 * k)
        }
        .scrollIndicators(.hidden)
        .refreshable { await yukle() }
        .task(id: (oyun.durum?.zaman.toplamDakika ?? 0) / 1440) { await yukle() }
    }

    private func yukle() async {
        do {
            let l = try await Sunucu.isArayanlar()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                liste = l
                hata = nil
            }
        } catch {
            hata = error.localizedDescription
        }
    }
}

/// CV kartı: yüz, ad, yaş, deneyim, iş türü ve maaş, görünen özellikler, işe al.
struct AdayKarti: View {
    let aday: Aday
    let piyasa: Int
    let bizimPay: Double
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    let alindi: () async -> Void
    @State private var secim = false
    @State private var onay = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * k) {
            HStack(alignment: .top, spacing: 12 * k) {
                YuzResmi(adres: aday.yuz, ad: aday.ad, boyut: 66 * k)
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text(aday.ad)
                        .font(.system(size: 18 * k, weight: .black, design: .rounded))
                        .lineLimit(1)
                    Text("\(aday.yas) yaş · \(SoforMetni.deneyim(aday.deneyim))")
                        .font(.system(size: 12.5 * k, weight: .medium))
                        .foregroundStyle(.secondary)
                    IsTuruRozeti(maasli: aday.maasli, maasKurus: aday.maasKurus, piyasa: piyasa,
                                 soforPayi: 1 - bizimPay, k: k)
                        .padding(.top, 2 * k)
                }
                Spacer(minLength: 0)
            }

            if !aday.ozellikler.isEmpty {
                OzellikListesi(ozellikler: aday.ozellikler, k: k)
            }

            Button { secim = true } label: {
                KartTusuEtiketi(baslik: "İşe al", simge: "person.crop.circle.badge.checkmark", vurgu: true, k: k)
            }
            .buttonStyle(BasmaStili())
            .disabled(oyun.isleniyor)
            .confirmationDialog(aday.ad, isPresented: $secim, titleVisibility: .visible) {
                ForEach(oyun.durum?.bostakiArabalar ?? []) { a in
                    Button("\(a.model.ad) · \(a.renkAdi)") { al(a.id) }
                }
                Button("Arabasız işe al") { al(nil) }
                Button("Vazgeç", role: .cancel) {}
            }
        }
        .padding(14 * k)
        .background(RoundedRectangle(cornerRadius: 20 * k, style: .continuous).fill(Color(white: 0.09)))
        .overlay(RoundedRectangle(cornerRadius: 20 * k, style: .continuous)
            .stroke(LinearGradient(colors: [Renkler.ana.opacity(0.35), .white.opacity(0.04)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .sensoryFeedback(.success, trigger: onay)
    }

    private func al(_ kiralamaId: String?) {
        Task {
            if await oyun.iseAl(aday.anahtar, kiralamaId: kiralamaId) {
                onay += 1
                await alindi()
            }
        }
    }
}

/// İlan ver ya da yayındaki ilanın başvuruları.
struct IlanSekmesi: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var liste: IlanListesi?
    @State private var hata: String?
    @State private var maasli = true
    @State private var maasTL: Double = 0
    @State private var veriliyor = false
    @State private var onay = 0

    private var acikIlan: IsIlani? { liste?.ilanlar.first { $0.acik } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14 * k) {
                if let liste {
                    if let ilan = acikIlan {
                        AcikIlanKarti(ilan: ilan, piyasa: liste.piyasaMaasiKurus, bizimPay: liste.bizimPay,
                                      oyun: oyun, k: k)
                        ForEach(ilan.basvurular) { a in
                            AdayKarti(aday: a, piyasa: liste.piyasaMaasiKurus, bizimPay: liste.bizimPay,
                                      oyun: oyun, k: k) { await yukle() }
                                .transition(.asymmetric(
                                    insertion: .move(edge: .top).combined(with: .opacity),
                                    removal: .scale(scale: 0.85).combined(with: .opacity)))
                        }
                    } else {
                        form(liste)
                    }

                    let gecmis = liste.ilanlar.filter { !$0.acik }
                    if !gecmis.isEmpty {
                        Text("Geçmiş ilanlar")
                            .font(.system(size: 17 * k, weight: .heavy, design: .rounded))
                            .padding(.top, 6 * k)
                        ForEach(gecmis) { i in
                            HStack {
                                IsTuruRozeti(maasli: i.isTuru == "maas", maasKurus: i.maasKurus, piyasa: nil,
                                             soforPayi: nil, k: k * 0.9)
                                Spacer()
                                Text("\(i.basvuruSayisi) başvuru")
                                    .font(.system(size: 12.5 * k, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(12 * k)
                            .background(RoundedRectangle(cornerRadius: 14 * k, style: .continuous)
                                .fill(Color.white.opacity(0.05)))
                        }
                    }
                } else if let hata {
                    Text(hata).font(.system(size: 13 * k)).foregroundStyle(.secondary).padding(.top, 30 * k)
                } else {
                    ProgressView().tint(.white).frame(maxWidth: .infinity).padding(.top, 40 * k)
                }
            }
            .padding(12 * k)
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: acikIlan?.basvurular.count)
        }
        .scrollIndicators(.hidden)
        .refreshable { await yukle() }
        .task { await yukle() }
        // Başvurular gün içinde teker teker gelir: ilan yayındayken liste tazelenir.
        .task(id: acikIlan?.id) {
            guard acikIlan != nil else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                if Task.isCancelled { break }
                await yukle()
            }
        }
        .sensoryFeedback(.success, trigger: onay)
    }

    @ViewBuilder
    private func form(_ liste: IlanListesi) -> some View {
        let piyasaTL = Double(liste.piyasaMaasiKurus / 100)
        let maas = Int(maasTL) * 100
        VStack(alignment: .leading, spacing: 16 * k) {
            Text("Yeni ilan")
                .font(.system(size: 22 * k, weight: .black, design: .rounded))

            Picker("", selection: $maasli) {
                Text("Maaşlı").tag(true)
                Text("Ortak").tag(false)
            }
            .pickerStyle(.segmented)

            if maasli {
                VStack(alignment: .leading, spacing: 8 * k) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(Bicim.para(maas))/gün")
                            .font(.system(size: 30 * k, weight: .black, design: .rounded))
                            .foregroundStyle(Renkler.ana)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: maas)
                        Spacer()
                        let fark = Int((maasTL / max(piyasaTL, 1) * 100 - 100).rounded())
                        Text(verbatim: fark == 0 ? "Piyasa" : (fark > 0 ? "Piyasa +%\(fark)" : "Piyasa −%\(-fark)"))
                            .font(.system(size: 12.5 * k, weight: .bold))
                            .foregroundStyle(fark >= 0 ? Renkler.para : Color.orange)
                    }
                    Slider(value: $maasTL, in: (piyasaTL * 0.5)...(piyasaTL * 2.5), step: 50)
                        .tint(Renkler.ana)
                    HStack {
                        Text(Bicim.para(liste.piyasaMaasiKurus / 2))
                        Spacer()
                        Text(Bicim.para(liste.piyasaMaasiKurus * 5 / 2))
                    }
                    .font(.system(size: 11 * k, weight: .medium))
                    .foregroundStyle(.secondary)
                }
            } else {
                Text(verbatim: "Şoföre %\(Int(((1 - liste.bizimPay) * 100).rounded())) · "
                    + "Bize %\(Int((liste.bizimPay * 100).rounded()))")
                    .font(.system(size: 15 * k, weight: .bold))
                    .foregroundStyle(.orange)
            }

            Button {
                Task { await ilanVer(maas) }
            } label: {
                KartTusuEtiketi(baslik: "İlan ver", simge: "megaphone.fill", vurgu: true, k: k * 1.1)
            }
            .buttonStyle(BasmaStili())
            .disabled(veriliyor)
        }
        .padding(16 * k)
        .background(RoundedRectangle(cornerRadius: 22 * k, style: .continuous).fill(Color(white: 0.09)))
        .onAppear { if maasTL == 0 { maasTL = piyasaTL } }
        .sensoryFeedback(.selection, trigger: Int(maasTL))
    }

    private func ilanVer(_ maas: Int) async {
        veriliyor = true
        defer { veriliyor = false }
        do {
            let l = try await Sunucu.ilanVer(isTuru: maasli ? "maas" : "ortak", maasKurus: maasli ? maas : 0)
            onay += 1
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { liste = l }
        } catch {
            oyun.hataGoster(error)
        }
    }

    private func yukle() async {
        do {
            let l = try await Sunucu.ilanlarim()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                liste = l
                hata = nil
            }
        } catch {
            hata = error.localizedDescription
        }
    }
}

/// Yayındaki ilan: kalan süre ve başvuru sayısı.
struct AcikIlanKarti: View {
    let ilan: IsIlani
    let piyasa: Int
    let bizimPay: Double
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var nabiz = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * k) {
            HStack(spacing: 8 * k) {
                Circle()
                    .fill(Renkler.para)
                    .frame(width: 9 * k, height: 9 * k)
                    .scaleEffect(nabiz ? 1.35 : 0.8)
                    .opacity(nabiz ? 0.6 : 1)
                Text("Yayında")
                    .font(.system(size: 13 * k, weight: .heavy))
                    .foregroundStyle(Renkler.para)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
                    Text("\(Bicim.sure(oyun.gecenDakika(an, ilan.bitis))) kaldı")
                        .font(.system(size: 12.5 * k, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            IsTuruRozeti(maasli: ilan.isTuru == "maas", maasKurus: ilan.maasKurus, piyasa: piyasa,
                         soforPayi: 1 - bizimPay, k: k)
            HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                Text("\(ilan.basvuruSayisi)")
                    .font(.system(size: 30 * k, weight: .black, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: ilan.basvuruSayisi)
                Text("başvuru")
                    .font(.system(size: 14 * k, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16 * k)
        .background(RoundedRectangle(cornerRadius: 22 * k, style: .continuous).fill(Color(white: 0.09)))
        .overlay(RoundedRectangle(cornerRadius: 22 * k, style: .continuous)
            .stroke(Renkler.para.opacity(0.35), lineWidth: 1))
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { nabiz = true }
        }
    }
}

/// Şoförlerim: her biri, defteri, zam isteği ve araba atama.
struct SoforlerimSekmesi: View {
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var liste: SoforListesi?
    @State private var hata: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12 * k) {
                if let liste {
                    if liste.soforler.isEmpty {
                        Label("Şoförün yok", systemImage: "person.2.slash")
                            .font(.system(size: 15 * k, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 40 * k)
                    }
                    ForEach(liste.soforler) { s in
                        SoforKarti(sofor: s, oyun: oyun, k: k) { await yukle() }
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                } else if let hata {
                    Text(hata).font(.system(size: 13 * k)).foregroundStyle(.secondary).padding(.top, 30 * k)
                } else {
                    ProgressView().tint(.white).padding(.top, 40 * k)
                }
            }
            .padding(12 * k)
        }
        .scrollIndicators(.hidden)
        .refreshable { await yukle() }
        // Şoförler değişince (zam isteği, ayrılma, atama, gün sonu) tazelenir.
        .task(id: oyun.durum?.soforler) { await yukle() }
        .task(id: (oyun.durum?.zaman.toplamDakika ?? 0) / 1440) { await yukle() }
    }

    private func yukle() async {
        do {
            let l = try await Sunucu.soforlerim()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                liste = l
                hata = nil
            }
        } catch {
            hata = error.localizedDescription
        }
    }
}

struct SoforKarti: View {
    let sofor: Sofor
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    let degisti: () async -> Void
    @State private var cikarOnay = false

    private var arac: Kiralama? {
        guard let id = sofor.kiralamaId else { return nil }
        return oyun.durum?.filoListesi.first { $0.id == id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * k) {
            HStack(alignment: .top, spacing: 12 * k) {
                YuzResmi(adres: sofor.yuz, ad: sofor.ad, boyut: 58 * k)
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text(sofor.ad)
                        .font(.system(size: 17 * k, weight: .black, design: .rounded))
                        .lineLimit(1)
                    Text("\(sofor.yas) yaş · \(SoforMetni.deneyim(sofor.deneyim))")
                        .font(.system(size: 12 * k, weight: .medium))
                        .foregroundStyle(.secondary)
                    IsTuruRozeti(maasli: sofor.maasli, maasKurus: sofor.maasKurus, piyasa: nil, soforPayi: nil, k: k)
                }
                Spacer(minLength: 0)
                durumCipi
            }

            if !sofor.ozellikler.isEmpty {
                OzellikListesi(ozellikler: sofor.ozellikler, k: k)
            }

            if let zam = sofor.zamIstegiKurus, sofor.durum != "ayrildi" {
                VStack(alignment: .leading, spacing: 8 * k) {
                    HStack {
                        Label("Zam istiyor", systemImage: "arrow.up.circle.fill")
                            .font(.system(size: 13.5 * k, weight: .heavy))
                            .foregroundStyle(.orange)
                        Spacer()
                        Text("\(Bicim.para(sofor.maasKurus)) → \(Bicim.para(zam))")
                            .font(.system(size: 13.5 * k, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    HStack(spacing: 8 * k) {
                        KartTusu(baslik: "Kabul", simge: "checkmark", vurgu: true, renk: Renkler.para,
                                 acik: !oyun.isleniyor, k: k) {
                            Task { if await oyun.zamCevap(sofor.id, kabul: true) { await degisti() } }
                        }
                        KartTusu(baslik: "Reddet", simge: "xmark", vurgu: true, renk: Renkler.varis,
                                 acik: !oyun.isleniyor, k: k) {
                            Task { if await oyun.zamCevap(sofor.id, kabul: false) { await degisti() } }
                        }
                    }
                }
                .padding(12 * k)
                .background(RoundedRectangle(cornerRadius: 14 * k, style: .continuous).fill(Color.orange.opacity(0.1)))
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            if let defter = sofor.defter, !defter.isEmpty {
                VStack(spacing: 6 * k) {
                    ForEach(defter.prefix(4)) { g in
                        HStack {
                            Text(oyun.gunTarihi(g.gun)).foregroundStyle(.secondary)
                            Spacer()
                            Text("\(g.yolculuk) yolculuk").foregroundStyle(.secondary)
                            Text(Bicim.para(g.oyuncuPayi ?? g.gelir))
                                .fontWeight(.bold)
                                .foregroundStyle(g.kapandi ? ((g.oyuncuPayi ?? 0) >= 0 ? Renkler.para : Renkler.varis)
                                                           : Color.primary)
                                .frame(minWidth: 70 * k, alignment: .trailing)
                        }
                        .font(.system(size: 12.5 * k, weight: .medium))
                        .monospacedDigit()
                    }
                }
                .padding(10 * k)
                .background(RoundedRectangle(cornerRadius: 12 * k, style: .continuous).fill(Color.white.opacity(0.05)))
            }

            if sofor.durum != "ayrildi" {
                HStack(spacing: 8 * k) {
                    if sofor.durum == "calisiyor" {
                        KartTusu(baslik: "Arabadan al", simge: "car.side.arrowtriangle.down.fill",
                                 acik: !oyun.isleniyor, k: k) {
                            Task { if await oyun.soforAta(sofor.id, kiralamaId: nil) { await degisti() } }
                        }
                    } else if let bostakiler = oyun.durum?.bostakiArabalar, !bostakiler.isEmpty {
                        Menu {
                            ForEach(bostakiler) { a in
                                Button("\(a.model.ad) · \(a.renkAdi)") {
                                    Task { if await oyun.soforAta(sofor.id, kiralamaId: a.id) { await degisti() } }
                                }
                            }
                        } label: {
                            KartTusuEtiketi(baslik: "Arabaya koy", simge: "car.fill", vurgu: true, k: k)
                        }
                    }
                    KartTusu(baslik: "İşten çıkar", simge: "person.fill.xmark", acik: !oyun.isleniyor, k: k) {
                        cikarOnay = true
                    }
                    .confirmationDialog(sofor.ad, isPresented: $cikarOnay, titleVisibility: .visible) {
                        Button("İşten çıkar", role: .destructive) {
                            Task { if await oyun.istenCikar(sofor.id) { await degisti() } }
                        }
                        Button("Vazgeç", role: .cancel) {}
                    }
                }
            }
        }
        .padding(14 * k)
        .background(RoundedRectangle(cornerRadius: 20 * k, style: .continuous).fill(Color(white: 0.09)))
        .opacity(sofor.durum == "ayrildi" ? 0.6 : 1)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: sofor.zamIstegiKurus)
    }

    private var durumBilgisi: (metin: String, renk: Color) {
        switch sofor.durum {
        case "calisiyor": return (arac.map { $0.model.ad } ?? "Çalışıyor", Renkler.para)
        case "bekliyor": return ("Araba bekliyor", Color.orange)
        default: return (SoforMetni.ayrilma(sofor.ayrilmaNedeni), Renkler.varis)
        }
    }

    private var durumCipi: some View {
        let renk = durumBilgisi.renk
        return Text(durumBilgisi.metin)
            .font(.system(size: 11 * k, weight: .heavy))
            .foregroundStyle(renk)
            .lineLimit(1)
            .padding(.horizontal, 8 * k)
            .padding(.vertical, 4 * k)
            .background(Capsule().fill(renk.opacity(0.15)))
            .frame(maxWidth: 120 * k, alignment: .trailing)
    }
}
