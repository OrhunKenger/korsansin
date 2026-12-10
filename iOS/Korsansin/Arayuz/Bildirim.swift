import SwiftUI

// Üstten kayan bildirim bandı (iOS bildirimi gibi): uygulama simgesi, gönderen, metin.
// Dokununca ilgili yer açılır, yukarı kaydırınca kapanır. Sırayla, birer kere gelir.

struct BildirimBandi: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu
    @State private var cekme: CGFloat = 0

    var body: some View {
        VStack {
            if let b = oyun.bant {
                BantIcerigi(bildirim: b)
                    .id(b.id)
                    .offset(y: min(0, cekme))
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { cekme = $0.translation.height }
                            .onEnded { d in
                                if d.translation.height < -24 { oyun.bantiKapat() }
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { cekme = 0 }
                            }
                    )
                    .onTapGesture { ac(b) }
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.92, anchor: .top)))
                    .sensoryFeedback(.impact(weight: .medium), trigger: b.id)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
    }

    private func ac(_ b: Bildirim) {
        oyun.bantiKapat()
        switch b.tur {
        case "mesaj":
            harita.mesajDurakId = b.veri?.durakId
            harita.telefonUygulamasi = "Mesajlar"
            harita.telefonAcik = true
        case "onur":
            harita.onurAcik = true
        case "rentacar":
            harita.telefonUygulamasi = "Kiralama"
            harita.telefonAcik = true
        default:
            break
        }
    }
}

private struct BantIcerigi: View {
    let bildirim: Bildirim

    var body: some View {
        let g = Gorunus(bildirim)
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: g.renkler, startPoint: .top, endPoint: .bottom))
                .frame(width: 38, height: 38)
                .overlay {
                    Image(systemName: g.simge)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .symbolEffect(.bounce, value: bildirim.id)
                }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(g.baslik)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let tutar = g.tutar {
                        Text(tutar)
                            .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                            .foregroundStyle(g.tutarRengi)
                    } else {
                        Text("şimdi")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(bildirim.metin)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cam(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    /// Bildirimin türüne göre simgesi, rengi, başlığı ve (varsa) tutarı.
    struct Gorunus {
        let simge: String
        let renkler: [Color]
        let baslik: String
        var tutar: String?
        var tutarRengi: Color = .primary

        init(_ b: Bildirim) {
            switch b.tur {
            case "mesaj":
                simge = "bubble.left.fill"
                renkler = [Color(red: 0.22, green: 0.84, blue: 0.78), Color(red: 0.04, green: 0.58, blue: 0.60)]
                baslik = b.gonderen
            case "polis":
                let gecti = b.veri?.sonuc == "gecti" || b.veri?.sonuc == "kontrol"
                simge = gecti ? "checkmark.shield.fill" : "light.beacon.max.fill"
                renkler = gecti
                    ? [Color(red: 0.20, green: 0.78, blue: 0.45), Color(red: 0.05, green: 0.52, blue: 0.28)]
                    : [Color(red: 0.95, green: 0.25, blue: 0.25), Color(red: 0.15, green: 0.30, blue: 0.85)]
                baslik = b.gonderen
                if let k = b.veri?.kurus {
                    tutar = "−\(Bicim.para(k))"
                    tutarRengi = Renkler.varis
                }
            case "onur":
                let d = b.veri?.degisim ?? 0
                simge = "shield.lefthalf.filled"
                renkler = [OnurRenk.renk(d > 0 ? 3 : 0), OnurRenk.renk(d > 0 ? 3 : 0).opacity(0.6)]
                baslik = b.veri?.bolgeDegisti == true ? (b.veri?.bolge ?? "Onur") : "Onur"
                tutar = "\(d > 0 ? "+" : "")\(d)"
                tutarRengi = d > 0 ? OnurRenk.renk(3) : OnurRenk.renk(0)
            case "rentacar":
                simge = "key.fill"
                renkler = [Color(red: 0.10, green: 0.78, blue: 0.74), Color(red: 0.0, green: 0.52, blue: 0.52)]
                baslik = b.gonderen
                if let k = b.veri?.kurus {
                    tutar = "−\(Bicim.para(k))"
                    tutarRengi = Renkler.varis
                }
            case "ehliyet":
                simge = "person.text.rectangle.fill"
                renkler = [Color(red: 0.25, green: 0.45, blue: 0.95), Color(red: 0.10, green: 0.25, blue: 0.70)]
                baslik = b.gonderen
            default:
                simge = "bell.fill"
                renkler = [Color(white: 0.55), Color(white: 0.35)]
                baslik = b.gonderen
            }
        }
    }
}
