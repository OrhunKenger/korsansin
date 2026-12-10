import SwiftUI

// Rent a car ekranları. Fiyat, filo ve kurallar sunucuda; burada sadece gösterilir.
// Haritadaki şube kartı ile telefondaki Kiralama uygulaması aynı şube/ilan ekranlarını kullanır.

// MARK: - Haritadaki şube kartı

struct SubeKarti: View {
    let subeId: Int
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let kapat: () -> Void
    @State private var bilgi: SubeIlanlari?

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                RentacarCephesi(firma: bilgi?.sube.firma, boy: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(bilgi?.sube.firma.ad ?? "Rent a Car")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .lineLimit(2)
                    Text(altBaslik)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .contentTransition(.opacity)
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

            if let b = bilgi {
                HStack(spacing: 10) {
                    if !b.yerinde {
                        KucukTus(baslik: "Yol tarifi", simge: "arrow.triangle.turn.up.right.diamond.fill",
                                 acik: oyun.durum?.kiralama != nil && oyun.durum?.gidis == nil && !oyun.isleniyor) {
                            Task { if await oyun.subeyeGit(b.sube.id) { kapat() } }
                        }
                    }
                    KucukTus(baslik: b.yerinde ? "Arabaları gör" : "Uygulamadan bak", simge: "car.2.fill",
                             vurgulu: b.yerinde, acik: true) {
                        harita.subeSayfasi = SubeSecimi(id: b.sube.id)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(16)
        .cam(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: bilgi)
        .task { await yukle() }
        .onChange(of: oyun.durum?.arac) { _, _ in Task { await yukle() } }
    }

    private var altBaslik: String {
        guard let b = bilgi else { return "Rent a Car" }
        var parca = [b.sube.ilce, b.sube.firma.buyuk ? "Zincir" : "Yerel"]
        if b.yerinde {
            parca.append("Buradasın")
        } else if let m = b.sube.mesafeM {
            parca.append(Bicim.km(m))
        }
        return parca.joined(separator: " · ")
    }

    private func yukle() async {
        do { bilgi = try await Sunucu.subeIlanlari(subeId) } catch { oyun.hataGoster(error) }
    }
}

struct KucukTus: View {
    let baslik: String
    let simge: String
    var vurgulu = false
    let acik: Bool
    let eylem: () -> Void

    var body: some View {
        Button(action: eylem) {
            HStack(spacing: 7) {
                Image(systemName: simge)
                Text(baslik)
            }
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(vurgulu ? .black : .primary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background {
                if vurgulu {
                    Capsule().fill(Renkler.ana)
                } else {
                    Capsule().fill(.thinMaterial)
                }
            }
        }
        .buttonStyle(BasmaStili())
        .disabled(!acik)
        .opacity(acik ? 1 : 0.45)
    }
}

// MARK: - Şubenin arabaları (haritadan açılan sayfa)

struct SubeSayfasi: View {
    let subeId: Int
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    @Environment(\.dismiss) private var kapat

    var body: some View {
        NavigationStack {
            SubeIlanEkrani(subeId: subeId, oyun: oyun) {
                harita.seciliYer = nil
                kapat()
            }
        }
    }
}

/// Şubenin bugünkü arabaları; seçilen araba için gün seçip kiralama.
struct SubeIlanEkrani: View {
    let subeId: Int
    @ObservedObject var oyun: OyunDeposu
    var kucuk = false  // telefon ekranında daha küçük yazı
    let kiralandi: () -> Void
    @State private var bilgi: SubeIlanlari?
    @State private var hata: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let b = bilgi {
                    SubeBasligi(bilgi: b, kucuk: kucuk)
                    if b.ilanlar.isEmpty {
                        Text("Boşta araba yok")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.top, 30)
                    }
                    ForEach(Array(b.ilanlar.enumerated()), id: \.element.id) { i, ilan in
                        NavigationLink {
                            KiralamaFormu(bilgi: b, ilan: ilan, oyun: oyun, kucuk: kucuk, kiralandi: kiralandi)
                        } label: {
                            IlanSatiri(ilan: ilan, kucuk: kucuk)
                        }
                        .buttonStyle(BasmaStili())
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .opacity))
                        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(i) * 0.04),
                                   value: bilgi?.ilanlar.count)
                    }
                } else if let hata {
                    Text(hata).font(.subheadline).foregroundStyle(.secondary).padding(.top, 40)
                } else {
                    ProgressView().padding(.top, 60)
                }
            }
            .padding(kucuk ? 12 : 16)
        }
        .navigationTitle(bilgi?.sube.firma.ad ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let b = try await Sunucu.subeIlanlari(subeId)
                withAnimation { bilgi = b }
            } catch {
                hata = error.localizedDescription
            }
        }
    }
}

struct SubeBasligi: View {
    let bilgi: SubeIlanlari
    var kucuk = false

    var body: some View {
        HStack(spacing: 12) {
            RentacarCephesi(firma: bilgi.sube.firma, boy: kucuk ? 48 : 60)
            VStack(alignment: .leading, spacing: 4) {
                Text(bilgi.sube.firma.ad)
                    .font(.system(size: kucuk ? 15 : 18, weight: .heavy, design: .rounded))
                Text("\(bilgi.sube.ilce) şubesi")
                    .font(kucuk ? .caption : .subheadline)
                    .foregroundStyle(.secondary)
                FiyatEtiketi(yerinde: bilgi.yerinde, kucuk: kucuk)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Şubede mi uygulamadan mı bakılıyor: fiyatlar ona göre.
struct FiyatEtiketi: View {
    let yerinde: Bool
    var kucuk = false

    var body: some View {
        Label(yerinde ? "Şube fiyatı" : "Uygulama fiyatı",
              systemImage: yerinde ? "storefront.fill" : "iphone")
            .font(.system(size: kucuk ? 10 : 12, weight: .bold))
            .foregroundStyle(yerinde ? Color.black : Color.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(yerinde ? Renkler.ana : Color.blue))
    }
}

struct IlanSatiri: View {
    let ilan: Ilan
    var kucuk = false

    var body: some View {
        HStack(spacing: 12) {
            AracSimgesi(model: ilan.model, boy: kucuk ? 38 : 46, renk: ilan.renk)
            VStack(alignment: .leading, spacing: 3) {
                Text(ilan.model.ad)
                    .font(.system(size: kucuk ? 14 : 16, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text("\(String(ilan.yil)) · \(Bicim.kmSayisi(ilan.km)) · \(ilan.model.yakitAdi)")
                    .font(.system(size: kucuk ? 10.5 : 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                if ilan.tur == "pay" {
                    Text(verbatim: "%\(Int((ilan.payOrani * 100).rounded()))")
                        .font(.system(size: kucuk ? 15 : 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.orange)
                    Text("kazançtan")
                        .font(.system(size: kucuk ? 9.5 : 11)).foregroundStyle(.secondary)
                } else {
                    Text(Bicim.para(ilan.gunlukKurus))
                        .font(.system(size: kucuk ? 14 : 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(Renkler.para)
                    Text("günlük")
                        .font(.system(size: kucuk ? 9.5 : 11)).foregroundStyle(.secondary)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(kucuk ? 10 : 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.thinMaterial))
        .contentShape(Rectangle())
    }
}

/// Sınıf rengiyle araba simgesi.
struct AracSimgesi: View {
    let model: ModelOzeti
    let boy: CGFloat
    var renk: String? = nil

    private var sinifRengi: Color {
        switch model.sinif {
        case "luks": Color(red: 0.12, green: 0.12, blue: 0.16)
        case "orta": Color(red: 0.20, green: 0.45, blue: 0.85)
        default: Color(red: 0.45, green: 0.50, blue: 0.56)
        }
    }

    var body: some View {
        if let ad = AracGorseli.ad(modelId: model.id, renk: renk) {
            // Modelin üstten görseli, yan yatırılmış.
            ZStack {
                RoundedRectangle(cornerRadius: boy * 0.28, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.93), Color(white: 0.82)],
                                         startPoint: .top, endPoint: .bottom))
                Image(ad)
                    .resizable()
                    .scaledToFit()
                    .frame(width: boy * 0.44, height: boy * 0.9)
                    .rotationEffect(.degrees(90))
                    .shadow(color: .black.opacity(0.25), radius: boy * 0.03, y: boy * 0.02)
            }
            .frame(width: boy, height: boy)
        } else {
            cizim
        }
    }

    private var cizim: some View {
        ZStack {
            RoundedRectangle(cornerRadius: boy * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [sinifRengi.opacity(0.85), sinifRengi], startPoint: .top, endPoint: .bottom))
            Image(systemName: model.yakit == "elektrik" ? "bolt.car.fill" : "car.side.fill")
                .font(.system(size: boy * 0.42, weight: .semibold))
                .foregroundStyle(model.sinif == "luks" ? Renkler.ana : .white)
        }
        .frame(width: boy, height: boy)
    }
}

// MARK: - Kiralama formu

struct KiralamaFormu: View {
    let bilgi: SubeIlanlari
    let ilan: Ilan
    @ObservedObject var oyun: OyunDeposu
    var kucuk = false
    let kiralandi: () -> Void
    @State private var gun = 1
    @State private var onay = 0

    var body: some View {
        let toplam = bilgi.toplam(ilan, gun: gun)
        let para = oyun.durum?.paraKurus ?? 0
        let yeter = toplam <= para
        let degisim = oyun.durum?.kiralama != nil

        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    AracSimgesi(model: ilan.model, boy: kucuk ? 64 : 84, renk: ilan.renk)
                    Text(ilan.model.ad)
                        .font(.system(size: kucuk ? 19 : 24, weight: .heavy, design: .rounded))
                    Text("\(String(ilan.yil)) · \(Bicim.kmSayisi(ilan.km))")
                        .font(kucuk ? .caption : .subheadline)
                        .foregroundStyle(.secondary)
                    FiyatEtiketi(yerinde: bilgi.yerinde, kucuk: kucuk)
                }
                .frame(maxWidth: .infinity)

                OzellikIzgarasi(model: ilan.model, kucuk: kucuk)

                if ilan.tur == "sabit" {
                    GunSecici(gun: $gun, enCok: bilgi.enCokGun, indirim: bilgi.indirim(gun), kucuk: kucuk)
                    HStack {
                        Text("Toplam").foregroundStyle(.secondary)
                        Spacer()
                        Text(Bicim.para(toplam))
                            .font(.system(size: kucuk ? 20 : 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(yeter ? Renkler.para : Renkler.varis)
                            .contentTransition(.numericText())
                    }
                    .animation(.snappy, value: toplam)
                } else {
                    GunSecici(gun: $gun, enCok: bilgi.enCokGun, indirim: 0, kucuk: kucuk)
                    HStack {
                        Text(verbatim: "Firma payı").foregroundStyle(.secondary)
                        Spacer()
                        Text(verbatim: "%\(Int((ilan.payOrani * 100).rounded())) · peşin yok")
                            .font(.system(size: kucuk ? 15 : 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.orange)
                    }
                }

                if degisim {
                    Text("Mevcut kiralama biter, kalan gün iade edilmez")
                        .font(kucuk ? .caption2 : .caption)
                        .foregroundStyle(.orange)
                }

                AnaTus(baslik: yeter ? "Kirala" : "Paran yetmiyor", acik: yeter && !oyun.isleniyor) {
                    Task {
                        if await oyun.kirala(subeId: bilgi.sube.id, ilanNo: ilan.no, gun: gun, yerinde: bilgi.yerinde) {
                            onay += 1
                            kiralandi()
                        }
                    }
                }
                .sensoryFeedback(.success, trigger: onay)
            }
            .padding(kucuk ? 12 : 18)
        }
        .navigationTitle(ilan.model.ad)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct OzellikIzgarasi: View {
    let model: ModelOzeti
    var kucuk = false

    var body: some View {
        let ogeler: [(String, String, String)] = [
            ("fuelpump.fill", model.yakitAdi, "Yakıt"),
            ("gauge.with.dots.needle.50percent", model.tuketimMetni, "Tüketim"),
            ("drop.fill", model.yakit == "elektrik" ? "\(Int(model.depo)) kWh" : "\(Int(model.depo)) L", "Depo"),
            ("star.fill", model.sinifAdi, "Sınıf"),
            ("sofa.fill", String(repeating: "●", count: model.konfor) + String(repeating: "○", count: 5 - model.konfor), "Konfor"),
            ("wrench.and.screwdriver.fill",
             String(repeating: "●", count: model.dayaniklilik) + String(repeating: "○", count: 5 - model.dayaniklilik),
             "Dayanıklılık"),
        ]
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(ogeler.indices, id: \.self) { i in
                let o = ogeler[i]
                HStack(spacing: 8) {
                    Image(systemName: o.0)
                        .font(.system(size: kucuk ? 11 : 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(o.2).font(.system(size: kucuk ? 9 : 10.5)).foregroundStyle(.secondary)
                        Text(o.1).font(.system(size: kucuk ? 11.5 : 13.5, weight: .semibold)).lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.thinMaterial))
            }
        }
    }
}

/// Gün seçici: eksi/artı ve hızlı kademeler (indirimin başladığı günler).
struct GunSecici: View {
    @Binding var gun: Int
    let enCok: Int
    let indirim: Double
    var kucuk = false

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { gun = max(1, gun - 1) } label: { Image(systemName: "minus") }
                    .buttonStyle(YuvarlakTus())
                Spacer()
                VStack(spacing: 2) {
                    Text("\(gun) gün")
                        .font(.system(size: kucuk ? 20 : 26, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: Double(gun)))
                    Text(verbatim: indirim > 0 ? "%\(Int((indirim * 100).rounded())) indirim" : " ")
                        .font(.system(size: kucuk ? 10 : 12, weight: .bold))
                        .foregroundStyle(Renkler.para)
                }
                Spacer()
                Button { gun = min(enCok, gun + 1) } label: { Image(systemName: "plus") }
                    .buttonStyle(YuvarlakTus())
            }
            HStack(spacing: 6) {
                ForEach([1, 3, 7, 30].filter { $0 <= enCok }, id: \.self) { g in
                    Button("\(g) gün") { gun = g }
                        .font(.system(size: kucuk ? 11 : 13, weight: .bold))
                        .foregroundStyle(gun == g ? .black : .primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(gun == g ? AnyShapeStyle(Renkler.ana) : AnyShapeStyle(Material.thinMaterial)))
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.thinMaterial))
        .animation(.snappy, value: gun)
        .sensoryFeedback(.selection, trigger: gun)
    }
}

struct YuvarlakTus: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold))
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.thinMaterial))
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Dükkân cephesi

/// Rent a car dükkânı: zincir firmalar modern cam cephe, yereller eski dükkân (Gemini görselleri).
/// Tabeladaki firma adı kodla, firmanın rengiyle yazılır.
struct RentacarCephesi: View {
    let firma: FirmaOzeti?
    let boy: CGFloat

    /// Görselin en-boy oranı ve tabelanın görsel içindeki yeri (oran: x, y, genişlik, yükseklik).
    private struct Olcu {
        let ad: String
        let oran: CGFloat
        let tabela: CGRect
        let zemin: Color
    }

    private static let buyuk = Olcu(ad: "rentacar-buyuk", oran: 2188.0 / 1014.0,
                                    tabela: CGRect(x: 0.3144, y: 0.0957, width: 0.3716, height: 0.1943),
                                    zemin: Color(red: 254 / 255, green: 254 / 255, blue: 254 / 255))
    private static let kucuk = Olcu(ad: "rentacar-kucuk", oran: 1613.0 / 1430.0,
                                    tabela: CGRect(x: 0.2244, y: 0.1846, width: 0.5542, height: 0.1077),
                                    zemin: Color(red: 245 / 255, green: 241 / 255, blue: 229 / 255))

    var body: some View {
        let o = (firma?.buyuk ?? true) ? Self.buyuk : Self.kucuk
        // Kare alana sığdır.
        let g = o.oran >= 1 ? boy : boy * o.oran
        let y = o.oran >= 1 ? boy / o.oran : boy
        let t = o.tabela

        ZStack(alignment: .topLeading) {
            Image(o.ad)
                .resizable()
                .interpolation(.high)
                .frame(width: g, height: y)

            Text(firma?.ad ?? "Rent a Car")
                .font(.system(size: y * t.height * 0.55, weight: .black, design: .rounded))
                .foregroundStyle(firma?.renkDegeri ?? Color(OyunKatmanlari.rentacarRengi))
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .padding(.horizontal, g * t.width * 0.06)
                .frame(width: g * t.width, height: y * t.height)
                .offset(x: g * t.minX, y: y * t.minY)
        }
        .frame(width: g, height: y)
        .frame(width: boy, height: boy)
    }
}

// MARK: - Harita altı paneller

/// Şubeye gidilirken: firma, kalan süre, vazgeç.
struct GidisPaneli: View {
    let gidis: Gidis
    @ObservedObject var oyun: OyunDeposu

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { ctx in
            let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
            let gecen = oyun.gecenDakika(gidis.baslangicAn, an)
            let kalan = max(0, gidis.rota.sureDk - gecen)
            let vardi = kalan <= 0

            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    RentacarCephesi(firma: gidis.sube.firma, boy: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vardi ? "Şubeye varıldı" : "Şubeye gidiliyor")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        Text(gidis.sube.firma.ad)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(gidis.sube.ilce)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 6) {
                    IlerlemeCubugu(oran: min(1, gecen / max(gidis.rota.sureDk, 0.01)),
                                   renk: Color(OyunKatmanlari.rentacarRengi))
                    HStack {
                        Text(vardi ? "Varıldı" : "\(Bicim.dakika(kalan)) kaldı")
                            .contentTransition(.numericText())
                        Spacer()
                        Text("Varış \(oyun.saat(oyun.oyunDakikasi(an) + kalan).saat)")
                    }
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                if !vardi {
                    KucukTus(baslik: "Vazgeç", simge: "xmark", acik: !oyun.isleniyor) {
                        Task { await oyun.gidisiBirak() }
                    }
                }
            }
            .padding(18)
            .cam(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
    }
}

/// Arabasızken: yolcu gelmez, kiralama uygulamasına yönlendirir.
struct ArabaYokHapi: View {
    let kirala: () -> Void
    @State private var salla = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "car.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("Araban yok")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Button(action: kirala) {
                Label("Kirala", systemImage: "key.fill")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Renkler.ana))
                    .scaleEffect(salla ? 1.06 : 1)
            }
            .buttonStyle(BasmaStili())
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .cam(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { salla = true }
        }
    }
}

// MARK: - Telefondaki Kiralama uygulaması

struct KiralamaUygulamasi: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    let k: CGFloat
    let kapat: () -> Void
    @State private var subeler: [SubeOzeti]?
    @State private var hata: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12 * k) {
                    if let kiralama = oyun.durum?.kiralama {
                        AktifKiralamaKarti(kiralama: kiralama, oyun: oyun, k: k)
                    } else {
                        Label("Araban yok", systemImage: "car.fill")
                            .font(.system(size: 13 * k, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }

                    Text("Yakındaki şubeler")
                        .font(.system(size: 18 * k, weight: .heavy, design: .rounded))
                        .padding(.top, 6 * k)

                    if let subeler {
                        ForEach(Array(subeler.enumerated()), id: \.element.id) { i, s in
                            SubeSatiri(sube: s, oyun: oyun, k: k) {
                                Task { if await oyun.subeyeGit(s.id) { kapat() } }
                            } kiralandi: {
                                kapat()
                            }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(Double(i) * 0.03),
                                       value: subeler.count)
                        }
                    } else if let hata {
                        Text(hata).font(.system(size: 13 * k)).foregroundStyle(.secondary)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 30 * k)
                    }
                }
                .padding(12 * k)
            }
            .navigationTitle("Kiralama")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task {
            do {
                let liste = try await Sunucu.subeler()
                withAnimation { subeler = liste }
            } catch {
                hata = error.localizedDescription
            }
        }
    }
}

struct SubeSatiri: View {
    let sube: SubeOzeti
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    let git: () -> Void
    let kiralandi: () -> Void

    var body: some View {
        HStack(spacing: 10 * k) {
            NavigationLink {
                SubeIlanEkrani(subeId: sube.id, oyun: oyun, kucuk: true, kiralandi: kiralandi)
            } label: {
                HStack(spacing: 10 * k) {
                    RentacarCephesi(firma: sube.firma, boy: 42 * k)
                    VStack(alignment: .leading, spacing: 2 * k) {
                        Text(sube.firma.ad)
                            .font(.system(size: 14 * k, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("\(sube.ilce) · \(Bicim.km(sube.mesafeM ?? 0))")
                            .font(.system(size: 11 * k))
                            .foregroundStyle(.secondary)
                        if sube.firma.turler.contains("pay") {
                            Text("Kazançtan pay")
                                .font(.system(size: 9.5 * k, weight: .bold))
                                .foregroundStyle(.orange)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(BasmaStili())

            if (sube.mesafeM ?? 0) > 80, oyun.durum?.kiralama != nil, oyun.durum?.gidis == nil {
                Button(action: git) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.system(size: 16 * k, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36 * k, height: 36 * k)
                        .background(Circle().fill(Color(OyunKatmanlari.rentacarRengi)))
                }
                .buttonStyle(BasmaStili())
            }
        }
        .padding(10 * k)
        .background(RoundedRectangle(cornerRadius: 16 * k, style: .continuous).fill(.thinMaterial))
    }
}

/// Aktif kiralama: araba, kalan süre, uzatma.
struct AktifKiralamaKarti: View {
    let kiralama: Kiralama
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat
    @State private var uzatGun = 1
    @State private var uzatAcik = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * k) {
            HStack(spacing: 10 * k) {
                AracSimgesi(model: kiralama.model, boy: 44 * k, renk: kiralama.renk)
                VStack(alignment: .leading, spacing: 2 * k) {
                    Text("\(kiralama.model.ad) · \(String(kiralama.yil))")
                        .font(.system(size: 15 * k, weight: .bold, design: .rounded))
                        .lineLimit(1)
                    Text(kiralama.sube.firma.ad)
                        .font(.system(size: 11 * k))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let an = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
                let kalan = oyun.gecenDakika(an, kiralama.bitis)
                HStack {
                    Image(systemName: "clock.fill")
                    Text("\(Bicim.sure(kalan)) kaldı")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Spacer()
                    if kiralama.payli {
                        Text(verbatim: "Firma payı %\(Int((kiralama.payOrani * 100).rounded()))")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.system(size: 12 * k, weight: .semibold))
                .foregroundStyle(kalan < 120 ? Renkler.varis : .secondary)
            }

            if uzatAcik {
                let tutar = kiralama.uzatmaTutari(uzatGun)
                let yeter = tutar <= (oyun.durum?.paraKurus ?? 0)
                GunSecici(gun: $uzatGun, enCok: max(1, kiralama.enCokUzatma),
                          indirim: kiralama.payli ? 0 : Indirim.oran(uzatGun, kiralama.indirimler), kucuk: true)
                Button {
                    Task {
                        if await oyun.uzat(gun: uzatGun) {
                            withAnimation(.spring) { uzatAcik = false }
                        }
                    }
                } label: {
                    Text(kiralama.payli ? "\(uzatGun) gün uzat" : "\(uzatGun) gün uzat · \(Bicim.para(tutar))")
                        .font(.system(size: 14 * k, weight: .heavy, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40 * k)
                        .background(Capsule().fill(Renkler.ana))
                }
                .buttonStyle(BasmaStili())
                .disabled(!yeter || oyun.isleniyor || kiralama.enCokUzatma < 1)
                .opacity(yeter ? 1 : 0.5)
            } else if kiralama.enCokUzatma > 0 {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { uzatAcik = true }
                } label: {
                    Label("Uzat", systemImage: "calendar.badge.plus")
                        .font(.system(size: 13 * k, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34 * k)
                        .background(Capsule().fill(.thinMaterial))
                }
                .buttonStyle(BasmaStili())
            }
        }
        .padding(12 * k)
        .background(RoundedRectangle(cornerRadius: 18 * k, style: .continuous).fill(.thinMaterial))
    }
}
