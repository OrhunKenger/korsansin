import SwiftUI

// ŞAG başvurusundaki belgeler, gerçeklerine benzer çizilir: kart ehliyet (2016 sonrası), araç tescil belgesi
// (ruhsat) ve adli sicil kaydı çıktısı. Veriler sunucuda üretilir (sag.ts → belgeleriUret).
// Her belge verilen genişliğe göre ölçeklenir (f = genişlik / 340).

enum BelgeTuru: String, CaseIterable, Identifiable {
    case ehliyet, ruhsat, sabika
    var id: String { rawValue }
    var ad: String {
        switch self {
        case .ehliyet: "Sürücü belgesi"
        case .ruhsat: "Araç ruhsatı"
        case .sabika: "Adli sicil kaydı"
        }
    }
    var simge: String {
        switch self {
        case .ehliyet: "person.text.rectangle.fill"
        case .ruhsat: "car.side.fill"
        case .sabika: "doc.text.fill"
        }
    }
    /// genişlik / yükseklik
    var oran: CGFloat {
        switch self {
        case .ehliyet: 85.6 / 54
        case .ruhsat: 1.42
        case .sabika: 0.78
        }
    }
}

struct BelgeGorunumu: View {
    let tur: BelgeTuru
    let belgeler: SagBelgeleri

    var body: some View {
        GeometryReader { g in
            let f = g.size.width / 340
            switch tur {
            case .ehliyet: EhliyetKarti(e: belgeler.ehliyet, f: f)
            case .ruhsat: RuhsatKarti(r: belgeler.ruhsat, f: f)
            case .sabika: SabikaKaydi(s: belgeler.sabika, f: f)
            }
        }
        .aspectRatio(tur.oran, contentMode: .fit)
    }
}

// MARK: - Ehliyet

struct EhliyetKarti: View {
    let e: SagBelgeleri.Ehliyet
    let f: CGFloat

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: 12 * f, style: .continuous)
        ZStack(alignment: .topLeading) {
            // Zemin: pembe-yeşil geçiş ve ince güvenlik desenleri.
            LinearGradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.88), Color(red: 0.93, green: 0.94, blue: 0.86),
                                    Color(red: 0.84, green: 0.92, blue: 0.95)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            GuvenlikDeseni(renk: Color(red: 0.75, green: 0.45, blue: 0.55).opacity(0.22), cizgi: 14, f: f)
            AyYildiz(renk: Color(red: 0.85, green: 0.15, blue: 0.2).opacity(0.10))
                .frame(width: 150 * f, height: 150 * f)
                .offset(x: 175 * f, y: 45 * f)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8 * f) {
                    Text("TR")
                        .font(.system(size: 15 * f, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 34 * f, height: 26 * f)
                        .background(RoundedRectangle(cornerRadius: 3 * f).fill(Color(red: 0.0, green: 0.2, blue: 0.6)))
                    VStack(alignment: .leading, spacing: 1 * f) {
                        Text("TÜRKİYE CUMHURİYETİ SÜRÜCÜ BELGESİ")
                            .font(.system(size: 10.5 * f, weight: .heavy))
                        Text("REPUBLIC OF TÜRKİYE DRIVING LICENCE")
                            .font(.system(size: 7.5 * f, weight: .semibold))
                            .foregroundStyle(.black.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                    AyYildiz(renk: Color(red: 0.85, green: 0.12, blue: 0.18))
                        .frame(width: 24 * f, height: 24 * f)
                }
                .foregroundStyle(Color(red: 0.12, green: 0.1, blue: 0.2))

                HStack(alignment: .top, spacing: 12 * f) {
                    VStack(spacing: 6 * f) {
                        VesikaFoto(f: f)
                            .frame(width: 82 * f, height: 104 * f)
                        Imza(metin: e.adi + e.soyadi)
                            .stroke(Color(red: 0.1, green: 0.15, blue: 0.45), style: StrokeStyle(lineWidth: 1.2 * f, lineCap: .round, lineJoin: .round))
                            .frame(width: 76 * f, height: 20 * f)
                    }
                    VStack(alignment: .leading, spacing: 3.5 * f) {
                        alan("1.", e.soyadi, kalin: true)
                        alan("2.", e.adi, kalin: true)
                        alan("3.", e.dogum)
                        HStack(spacing: 10 * f) {
                            alan("4a.", e.verilis)
                            alan("4b.", e.gecerlilik)
                        }
                        alan("4c.", e.veren)
                        alan("4d.", e.tc)
                        alan("5.", e.belgeNo)
                        HStack(spacing: 6 * f) {
                            Text("9.").font(.system(size: 7.5 * f, weight: .bold)).foregroundStyle(.black.opacity(0.5))
                            Text(e.siniflar)
                                .font(.system(size: 13 * f, weight: .black))
                                .padding(.horizontal, 6 * f)
                                .background(RoundedRectangle(cornerRadius: 3 * f).stroke(.black.opacity(0.5), lineWidth: 0.8 * f))
                            Image(systemName: "car.side")
                                .font(.system(size: 13 * f))
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 10 * f)
            }
            .padding(14 * f)
        }
        .clipShape(sekil)
        .overlay(sekil.stroke(.black.opacity(0.12), lineWidth: 0.8 * f))
        .overlay(Hologram(f: f).clipShape(sekil).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.35), radius: 10 * f, y: 5 * f)
    }

    private func alan(_ no: String, _ deger: String, kalin: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4 * f) {
            Text(no).font(.system(size: 7.5 * f, weight: .bold)).foregroundStyle(.black.opacity(0.5))
            Text(deger)
                .font(.system(size: (kalin ? 12 : 9.5) * f, weight: kalin ? .heavy : .semibold))
                .foregroundStyle(Color(red: 0.1, green: 0.1, blue: 0.15))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

// MARK: - Ruhsat

struct RuhsatKarti: View {
    let r: SagBelgeleri.Ruhsat
    let f: CGFloat

    var body: some View {
        let sekil = RoundedRectangle(cornerRadius: 8 * f, style: .continuous)
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.86, green: 0.93, blue: 0.86), Color(red: 0.93, green: 0.95, blue: 0.88)],
                           startPoint: .top, endPoint: .bottom)
            GuvenlikDeseni(renk: Color(red: 0.25, green: 0.5, blue: 0.35).opacity(0.18), cizgi: 18, f: f)
            AyYildiz(renk: Color(red: 0.2, green: 0.45, blue: 0.3).opacity(0.10))
                .frame(width: 170 * f, height: 170 * f)
                .offset(x: 90 * f, y: 40 * f)

            VStack(alignment: .leading, spacing: 8 * f) {
                HStack(alignment: .top) {
                    AyYildiz(renk: Color(red: 0.85, green: 0.12, blue: 0.18))
                        .frame(width: 22 * f, height: 22 * f)
                    VStack(alignment: .leading, spacing: 1 * f) {
                        Text("TÜRKİYE CUMHURİYETİ").font(.system(size: 9 * f, weight: .bold))
                        Text("ARAÇ TESCİL BELGESİ").font(.system(size: 12 * f, weight: .black))
                    }
                    Spacer()
                    Text(r.seri)
                        .font(.system(size: 11 * f, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.75, green: 0.1, blue: 0.12))
                }
                .foregroundStyle(Color(red: 0.08, green: 0.2, blue: 0.12))

                Rectangle().fill(Color(red: 0.2, green: 0.4, blue: 0.28).opacity(0.4)).frame(height: 0.8 * f)

                HStack(alignment: .top, spacing: 14 * f) {
                    VStack(alignment: .leading, spacing: 5 * f) {
                        alan("(A)", "Plaka", r.plaka, kalin: true)
                        alan("(B)", "İlk tescil tarihi", r.ilkTescil)
                        alan("(I)", "Tescil tarihi", r.tescil)
                        alan("(D.1)", "Markası", r.marka)
                        alan("(D.2)", "Tipi", r.tip)
                        alan("(D.4)", "Model yılı", String(r.modelYili))
                    }
                    VStack(alignment: .leading, spacing: 5 * f) {
                        alan("(R)", "Rengi", r.renk)
                        alan("(E)", "Şase no", r.sasi, mono: true)
                        alan("(P.5)", "Motor no", r.motor, mono: true)
                        alan("(C.1.1)", "Sahibi", r.sahibi)
                        alan("(Y.1)", "Kullanım amacı", r.kullanim)
                    }
                }
            }
            .padding(14 * f)
        }
        .clipShape(sekil)
        .overlay(sekil.stroke(Color(red: 0.2, green: 0.4, blue: 0.28).opacity(0.35), lineWidth: 1 * f))
        .shadow(color: .black.opacity(0.35), radius: 10 * f, y: 5 * f)
    }

    private func alan(_ kod: String, _ ad: String, _ deger: String, kalin: Bool = false, mono: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1 * f) {
            HStack(spacing: 3 * f) {
                Text(kod).fontWeight(.heavy)
                Text(ad)
            }
            .font(.system(size: 6.5 * f, weight: .semibold))
            .foregroundStyle(Color(red: 0.2, green: 0.35, blue: 0.25))
            Text(deger)
                .font(.system(size: (kalin ? 13 : 9) * f, weight: kalin ? .black : .bold, design: mono ? .monospaced : .default))
                .foregroundStyle(Color(red: 0.08, green: 0.1, blue: 0.1))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
        }
    }
}

// MARK: - Adli sicil kaydı

struct SabikaKaydi: View {
    let s: SagBelgeleri.Sabika
    let f: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            Color(white: 0.985)
            AyYildiz(renk: Color(red: 0.85, green: 0.15, blue: 0.2).opacity(0.05))
                .frame(width: 230 * f, height: 230 * f)
                .offset(y: 130 * f)

            VStack(spacing: 10 * f) {
                HStack(alignment: .center, spacing: 10 * f) {
                    AyYildiz(renk: Color(red: 0.85, green: 0.12, blue: 0.18))
                        .frame(width: 30 * f, height: 30 * f)
                    VStack(alignment: .leading, spacing: 1 * f) {
                        Text("T.C. ADALET BAKANLIĞI").font(.system(size: 11 * f, weight: .heavy))
                        Text("Adli Sicil ve İstatistik Genel Müdürlüğü").font(.system(size: 8.5 * f, weight: .medium))
                    }
                    Spacer()
                    Text(s.tarih).font(.system(size: 8.5 * f, weight: .semibold))
                }
                .foregroundStyle(.black.opacity(0.85))

                Text("ADLİ SİCİL KAYDI")
                    .font(.system(size: 15 * f, weight: .black))
                    .tracking(1.5 * f)
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.top, 4 * f)

                VStack(spacing: 0) {
                    satir("T.C. Kimlik No", s.tc)
                    satir("Adı Soyadı", s.adSoyad)
                    satir("Belge No", s.belgeNo)
                    satir("Düzenlenme Tarihi", s.tarih, son: true)
                }
                .overlay(Rectangle().stroke(.black.opacity(0.35), lineWidth: 0.7 * f))

                Text(s.sonuc)
                    .font(.system(size: 13 * f, weight: .black))
                    .foregroundStyle(.black.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12 * f)
                    .overlay(Rectangle().stroke(.black.opacity(0.6), lineWidth: 1.2 * f))
                    .padding(.top, 4 * f)

                Spacer(minLength: 0)

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3 * f) {
                        Barkod(metin: s.belgeNo)
                            .fill(.black.opacity(0.85))
                            .frame(width: 150 * f, height: 30 * f)
                        Text("Doğrulama kodu: \(s.dogrulama)")
                            .font(.system(size: 7.5 * f, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.black.opacity(0.7))
                    }
                    Spacer()
                    KareKod(metin: s.dogrulama)
                        .fill(.black.opacity(0.85))
                        .frame(width: 54 * f, height: 54 * f)
                }
            }
            .padding(18 * f)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4 * f))
        .shadow(color: .black.opacity(0.35), radius: 10 * f, y: 5 * f)
    }

    private func satir(_ ad: String, _ deger: String, son: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(ad)
                    .font(.system(size: 8.5 * f, weight: .bold))
                    .frame(width: 110 * f, alignment: .leading)
                    .padding(.horizontal, 6 * f)
                Rectangle().fill(.black.opacity(0.3)).frame(width: 0.6 * f)
                Text(deger)
                    .font(.system(size: 9 * f, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 6 * f)
                Spacer(minLength: 0)
            }
            .frame(height: 20 * f)
            .foregroundStyle(.black.opacity(0.85))
            if !son { Rectangle().fill(.black.opacity(0.3)).frame(height: 0.6 * f) }
        }
    }
}

// MARK: - Çizim parçaları

/// İnce dalgalı güvenlik çizgileri (gerçek belgelerdeki gilyoş deseni gibi).
struct GuvenlikDeseni: View {
    let renk: Color
    let cizgi: Int
    let f: CGFloat

    var body: some View {
        Canvas { ctx, boyut in
            for i in 0..<cizgi {
                var yol = Path()
                let taban = boyut.height * CGFloat(i) / CGFloat(cizgi - 1)
                let genlik = (6 + CGFloat(i % 4) * 2) * f
                let dalga = boyut.width / (2.5 + CGFloat(i % 3) * 0.7)
                yol.move(to: CGPoint(x: 0, y: taban))
                var x: CGFloat = 0
                while x <= boyut.width {
                    let y = taban + sin(x / dalga * .pi * 2 + CGFloat(i)) * genlik
                        + cos(x / (dalga * 0.37) + CGFloat(i) * 0.5) * genlik * 0.3
                    yol.addLine(to: CGPoint(x: x, y: y))
                    x += 2
                }
                ctx.stroke(yol, with: .color(renk), lineWidth: 0.5 * f)
            }
        }
    }
}

/// Ay yıldız.
struct AyYildiz: View {
    let renk: Color

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            ZStack {
                Circle().fill(renk)
                    .frame(width: s * 0.62, height: s * 0.62)
                    .offset(x: -s * 0.08)
                Circle().fill(.black)
                    .frame(width: s * 0.5, height: s * 0.5)
                    .offset(x: s * 0.0)
                    .blendMode(.destinationOut)
                Yildiz()
                    .fill(renk)
                    .frame(width: s * 0.28, height: s * 0.28)
                    .rotationEffect(.degrees(-18))
                    .offset(x: s * 0.2)
            }
            .frame(width: g.size.width, height: g.size.height)
            .compositingGroup()
        }
    }
}

struct Yildiz: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let dis = min(r.width, r.height) / 2, ic = dis * 0.4
        var p = Path()
        for i in 0..<10 {
            let aci = CGFloat(i) * .pi / 5 - .pi / 2
            let y = i.isMultiple(of: 2) ? dis : ic
            let n = CGPoint(x: c.x + cos(aci) * y, y: c.y + sin(aci) * y)
            if i == 0 { p.move(to: n) } else { p.addLine(to: n) }
        }
        p.closeSubpath()
        return p
    }
}

/// Vesikalık fotoğraf yeri: açık mavi zemin, siluet.
struct VesikaFoto: View {
    let f: CGFloat
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.82, green: 0.88, blue: 0.95), Color(red: 0.7, green: 0.78, blue: 0.88)],
                           startPoint: .top, endPoint: .bottom)
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color(red: 0.32, green: 0.36, blue: 0.44))
                .padding(.horizontal, 10 * f)
                .offset(y: 8 * f)
        }
        .clipShape(RoundedRectangle(cornerRadius: 3 * f))
        .overlay(RoundedRectangle(cornerRadius: 3 * f).stroke(.black.opacity(0.15), lineWidth: 0.6 * f))
    }
}

/// İsimden üretilen el yazısı imza.
struct Imza: Shape {
    let metin: String
    func path(in r: CGRect) -> Path {
        var t = UInt64(truncatingIfNeeded: metin.unicodeScalars.reduce(7) { $0 &* 31 &+ Int($1.value) })
        func rnd() -> CGFloat {
            t = t &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((t >> 33) % 1000) / 1000
        }
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.2))
        let n = 7
        for i in 1...n {
            let x = r.minX + r.width * CGFloat(i) / CGFloat(n)
            let y = r.minY + r.height * (0.15 + rnd() * 0.7)
            p.addQuadCurve(to: CGPoint(x: x, y: y),
                           control: CGPoint(x: x - r.width / CGFloat(n) * (0.2 + rnd() * 0.6), y: r.minY + r.height * rnd()))
        }
        p.move(to: CGPoint(x: r.minX + r.width * 0.15, y: r.maxY * 0.95))
        p.addLine(to: CGPoint(x: r.maxX * 0.9, y: r.maxY * 0.85))
        return p
    }
}

/// Belgenin numarasından çizgili barkod.
struct Barkod: Shape {
    let metin: String
    func path(in r: CGRect) -> Path {
        var t = UInt64(truncatingIfNeeded: metin.unicodeScalars.reduce(17) { $0 &* 131 &+ Int($1.value) })
        var p = Path()
        var x = r.minX
        while x < r.maxX {
            t = t &* 6364136223846793005 &+ 1442695040888963407
            let kalinlik = r.width / 95 * CGFloat(1 + (t >> 40) % 3)
            if (t >> 20) % 2 == 0 { p.addRect(CGRect(x: x, y: r.minY, width: kalinlik, height: r.height)) }
            x += kalinlik + r.width / 140
        }
        return p
    }
}

/// Doğrulama kodundan karekod görünümü (köşelerde üç bulucu kare).
struct KareKod: Shape {
    let metin: String
    func path(in r: CGRect) -> Path {
        let n = 21
        let h = r.width / CGFloat(n)
        var t = UInt64(truncatingIfNeeded: metin.unicodeScalars.reduce(29) { $0 &* 257 &+ Int($1.value) })
        var p = Path()
        func bulucu(_ x: Int, _ y: Int) -> Bool {
            for (bx, by) in [(0, 0), (n - 7, 0), (0, n - 7)] where x >= bx && x < bx + 7 && y >= by && y < by + 7 {
                let dx = x - bx, dy = y - by
                return dx == 0 || dy == 0 || dx == 6 || dy == 6 || (dx >= 2 && dx <= 4 && dy >= 2 && dy <= 4)
            }
            return false
        }
        func bulucuAlani(_ x: Int, _ y: Int) -> Bool {
            (x < 8 && y < 8) || (x >= n - 8 && y < 8) || (x < 8 && y >= n - 8)
        }
        for y in 0..<n {
            for x in 0..<n {
                let dolu: Bool
                if bulucuAlani(x, y) {
                    dolu = bulucu(x, y)
                } else {
                    t = t &* 6364136223846793005 &+ 1442695040888963407
                    dolu = (t >> 33) % 2 == 0
                }
                if dolu { p.addRect(CGRect(x: r.minX + CGFloat(x) * h, y: r.minY + CGFloat(y) * h, width: h, height: h)) }
            }
        }
        return p
    }
}

/// Kart ehliyetin üstünde yavaşça kayan hologram parıltısı.
struct Hologram: View {
    let f: CGFloat
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6
            GeometryReader { g in
                LinearGradient(colors: [.clear, Color(red: 0.6, green: 0.9, blue: 1).opacity(0.22),
                                        Color(red: 1, green: 0.7, blue: 0.95).opacity(0.18), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.45)
                    .rotationEffect(.degrees(20))
                    .offset(x: -g.size.width * 0.5 + g.size.width * 2 * t)
                    .blendMode(.plusLighter)
            }
        }
    }
}
