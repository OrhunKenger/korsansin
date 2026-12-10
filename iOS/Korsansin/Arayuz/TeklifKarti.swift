import SwiftUI

/// Yeni yolcu teklifi: kim, nereden nereye, ne kadar. Tek bakışta anlaşılır.
struct TeklifKarti: View {
    let yolculuk: Yolculuk
    @ObservedObject var oyun: OyunDeposu

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                Avatar(ad: yolculuk.yolcuAdi)
                VStack(alignment: .leading, spacing: 2) {
                    if yolculuk.acilHasta {
                        AcilRozeti(onur: yolculuk.acilOnur)
                    } else if yolculuk.sagdan {
                        SagRozeti()
                    } else {
                        Text("Yeni yolcu")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                    }
                    Text(yolculuk.yolcuAdi)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                }
                Spacer()
                GeriSayim(bitis: yolculuk.teklifBitis, oyun: oyun)
            }

            GuzergahSatiri(alis: yolculuk.alis, varis: yolculuk.varis)

            HStack(alignment: .firstTextBaseline) {
                Label(Bicim.km(yolculuk.yolculukRota.mesafeM), systemImage: "road.lanes")
                Label(Bicim.dakika(yolculuk.yolculukRota.sureDk), systemImage: "clock")
                Spacer()
                Text(Bicim.para(yolculuk.ucretKurus))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Renkler.para)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)

            if let pay = yolculuk.durakPayiKurus, pay > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "car.rear.fill")
                    Text("Durak payı %\(Int(((yolculuk.durakPayiOrani ?? 0) * 100).rounded()))")
                    Spacer()
                    Text("−\(Bicim.para(pay))").monospacedDigit()
                }
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.top, -8)
            }

            if let c = yolculuk.cevirme, !c.uyari.isEmpty, !c.dolasildi {
                CevirmeUyarisi(uyarilar: c.uyari)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if !yakitYeter, let y = oyun.durum?.yakit {
                HStack(spacing: 8) {
                    Image(systemName: "fuelpump.exclamationmark.fill")
                    Text("Yakıt yetmiyor: \(Bicim.litre(yolculuk.yakitL)) lazım, depoda \(Bicim.litre(y.litre))")
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Renkler.varis)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: 10) {
                Button { Task { await oyun.reddet() } } label: {
                    Text("Reddet")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .cam(Capsule(), etkilesimli: true)
                }
                .frame(width: dolasDk == nil ? 120 : 92)

                if yakitYeter, let dk = dolasDk {
                    Button { Task { await oyun.kabulEt(dolas: true) } } label: {
                        VStack(spacing: 0) {
                            Text("Dolaş")
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                            Text("+\(dk) dk")
                                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                                .opacity(0.75)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .renkliCam(Capsule(), renk: PolisRenk.mavi)
                    }
                }

                if yakitYeter {
                    Button { Task { await oyun.kabulEt() } } label: {
                        Text("Kabul Et")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .renkliCam(Capsule(), renk: Renkler.ana)
                    }
                } else {
                    Button { yakitKartiAcik = true } label: {
                        Label("Yakıt Al", systemImage: "fuelpump.fill")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .renkliCam(Capsule(), renk: Renkler.ana)
                    }
                }
            }
            .buttonStyle(BasmaStili())
            .disabled(oyun.isleniyor)
        }
        .padding(18)
        .cam(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .sensoryFeedback(.impact(weight: .medium), trigger: yolculuk.id)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: yakitYeter)
        .sheet(isPresented: $yakitKartiAcik) {
            TumYakitlarKarti(oyun: oyun)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(34)
                .presentationBackground(.black)
        }
    }

    @State private var yakitKartiAcik = false

    /// Durağın haber verdiği çevirme rotadaysa dolaşma süresi (dolaşan yol yoksa nil).
    private var dolasDk: Int? {
        guard let c = yolculuk.cevirme, !c.dolasildi else { return nil }
        return c.dolasEkDk
    }

    private var yakitYeter: Bool {
        guard let y = oyun.durum?.yakit else { return true }
        return y.litre >= yolculuk.yakitL
    }
}

/// Alış → varış, tür simgeleriyle.
struct GuzergahSatiri: View {
    let alis: Yer
    let varis: Yer

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Circle().fill(Renkler.alis).frame(width: 12, height: 12)
                Rectangle().fill(.secondary.opacity(0.35)).frame(width: 2, height: 22)
                Image(systemName: "flag.checkered")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Renkler.varis)
            }
            VStack(alignment: .leading, spacing: 14) {
                YerSatiri(yer: alis)
                YerSatiri(yer: varis)
            }
            Spacer(minLength: 0)
        }
    }
}

struct YerSatiri: View {
    let yer: Yer

    var body: some View {
        let tur = OyunKatmanlari.yerTuru(yer.tur)
        HStack(spacing: 8) {
            Image(systemName: tur?.simge ?? "mappin")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color(tur?.renk ?? .systemGray)))
            Text(yer.ad)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// Yolcunun baş harfleri, adından üretilen sabit bir renkle.
struct Avatar: View {
    let ad: String

    var body: some View {
        let harfler = ad.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        let renkler: [Color] = [.orange, .pink, .purple, .indigo, .teal, .mint, .blue, .red]
        let renk = renkler[abs(ad.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % renkler.count]
        Text(harfler)
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(Circle().fill(renk.gradient))
            .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1.5))
    }
}

/// Teklifin kalan süresi: azalan halka.
struct GeriSayim: View {
    let bitis: Date
    @ObservedObject var oyun: OyunDeposu
    @State private var toplam: TimeInterval?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let simdi = ctx.date.addingTimeInterval(oyun.sunucuSimdi.timeIntervalSinceNow)
            let kalan = max(0, bitis.timeIntervalSince(simdi))
            let oran = toplam.map { $0 > 0 ? kalan / $0 : 0 } ?? 1
            ZStack {
                Circle().stroke(.secondary.opacity(0.2), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: oran)
                    .stroke(kalan < 8 ? Renkler.varis : Renkler.ana,
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(kalan.rounded(.up)))")
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
            }
            .frame(width: 40, height: 40)
        }
        .onAppear {
            if toplam == nil { toplam = max(1, bitis.timeIntervalSince(oyun.sunucuSimdi)) }
        }
    }
}

/// Teklif ve yolculuk kartında: yolcu ŞAG uygulamasından geldi.
struct SagRozeti: View {
    var body: some View {
        HStack(spacing: 5) {
            Text("ŞAG")
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(SagRenk.yesil))
            Text("ŞAG'dan geldi")
                .font(.caption.weight(.bold))
                .foregroundStyle(SagRenk.yesil)
        }
        .transition(.scale.combined(with: .opacity))
    }
}

/// Acil hasta teklifi: kırmızı yanıp sönen rozet ve kazandıracağı onur.
struct AcilRozeti: View {
    let onur: Int?
    @State private var yan = false

    var body: some View {
        HStack(spacing: 6) {
            Label("Acil hasta", systemImage: "cross.case.fill")
                .font(.caption.weight(.heavy))
                .textCase(.uppercase)
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Renkler.varis.opacity(yan ? 1 : 0.65)))
            if let onur {
                Label("+\(onur) Onur", systemImage: "shield.lefthalf.filled")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(OnurRenk.renk(3))
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { yan = true }
        }
    }
}

/// Rotada durağın haber verdiği çevirme var: kırmızı satır.
struct CevirmeUyarisi: View {
    let uyarilar: [YolculukCevirmesi.Uyari]

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "light.beacon.max.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(PolisRenk.kirmizi)
                .symbolEffect(.pulse)
            VStack(alignment: .leading, spacing: 1) {
                Text("Rotada çevirme var")
                    .font(.system(size: 14.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(PolisRenk.kirmizi)
                Text(uyarilar.map(\.ad).joined(separator: " · "))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(PolisRenk.kirmizi.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(PolisRenk.kirmizi.opacity(0.35), lineWidth: 1))
    }
}
