import SwiftUI

/// Telefondaki Ayarlar uygulaması: oyunun ayarları. Seçimler hatırlanır (HaritaDurumu saklar).
struct AyarlarUygulamasi: View {
    @ObservedObject var harita: HaritaDurumu
    @ObservedObject var oyun: OyunDeposu
    let k: CGFloat

    var body: some View {
        NavigationStack {
            List {
                Section("Oyuncu") {
                    NavigationLink {
                        OnurSayfasiGorunumu(oyun: oyun)
                            .navigationTitle("Onur")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        let o = oyun.durum?.onur
                        HStack {
                            AyarSatiri(ad: "Onur", simge: "shield.lefthalf.filled",
                                       renk: OnurRenk.renk(o?.bolgeNo ?? 2), k: k)
                            Spacer()
                            Text(o?.bolge ?? "").foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Harita") {
                    Toggle(isOn: $harita.trafikAcik) {
                        AyarSatiri(ad: "Trafik", simge: "car.2.fill", renk: .red, k: k)
                    }
                    Toggle(isOn: $harita.otoyolAcik) {
                        AyarSatiri(ad: "Otoyollar", simge: "road.lanes", renk: .orange, k: k)
                    }
                    Toggle(isOn: $harita.filoRotaAcik) {
                        AyarSatiri(ad: "Şoför rotaları", simge: "point.topleft.down.to.point.bottomright.curvepath.fill",
                                   renk: .teal, k: k)
                    }
                }

                Section("Haritada göster") {
                    ForEach(OyunKatmanlari.yerTurleri, id: \.tur) { t in
                        Toggle(isOn: Binding(
                            get: { !harita.gizliTurler.contains(t.tur) },
                            set: { _ in harita.turuDegistir(t.tur) })) {
                            AyarSatiri(ad: t.ad, simge: t.simge, renk: Color(t.renk), k: k)
                        }
                    }
                }

                Section {
                    HStack {
                        AyarSatiri(ad: "Sürüm", simge: "info.circle.fill", renk: .gray, k: k)
                        Spacer()
                        Text(surum).foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .tint(Renkler.para)
            .font(.system(size: 15 * k))
            .navigationTitle("Ayarlar")
            .toolbarBackground(Color.black, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.selection, trigger: harita.gizliTurler)
        .sensoryFeedback(.selection, trigger: harita.trafikAcik)
        .sensoryFeedback(.selection, trigger: harita.otoyolAcik)
        .sensoryFeedback(.selection, trigger: harita.filoRotaAcik)
    }

    private var surum: String {
        let b = Bundle.main.infoDictionary
        let s = b?["CFBundleShortVersionString"] as? String ?? "-"
        let n = b?["CFBundleVersion"] as? String ?? "-"
        return "\(s) (\(n))"
    }
}

/// iOS ayarlarındaki gibi renkli kare simge + ad.
struct AyarSatiri: View {
    let ad: String
    let simge: String
    let renk: Color
    let k: CGFloat

    var body: some View {
        HStack(spacing: 12 * k) {
            Image(systemName: simge)
                .font(.system(size: 14 * k, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29 * k, height: 29 * k)
                .background(RoundedRectangle(cornerRadius: 7 * k, style: .continuous).fill(renk.gradient))
            Text(ad)
        }
    }
}
