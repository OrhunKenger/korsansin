import SwiftUI

/// Haritada hangi yer türlerinin görüneceğini oyuncu seçer (seçim hatırlanır).
struct KatmanDugmesi: View {
    @ObservedObject var durum: HaritaDurumu

    var body: some View {
        Menu {
            Section("Yol durumu") {
                Toggle(isOn: $durum.trafikAcik) {
                    Label("Trafik", systemImage: "car.2.fill")
                }
                Toggle(isOn: $durum.otoyolAcik) {
                    Label("Otoyollar", systemImage: "road.lanes")
                }
            }
            Section("Haritada göster") {
                ForEach(OyunKatmanlari.yerTurleri, id: \.tur) { t in
                    Toggle(isOn: Binding(
                        get: { !durum.gizliTurler.contains(t.tur) },
                        set: { _ in durum.turuDegistir(t.tur) })) {
                        Label(t.ad, systemImage: t.simge)
                    }
                }
            }
        } label: {
            Image(systemName: "square.3.layers.3d")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 54, height: 54)
                .cam(Circle(), etkilesimli: true)
        }
        .menuActionDismissBehavior(.disabled)  // birkaç türü art arda açıp kapatabilsin
        .sensoryFeedback(.selection, trigger: durum.gizliTurler)
        .sensoryFeedback(.selection, trigger: durum.trafikAcik)
        .sensoryFeedback(.selection, trigger: durum.otoyolAcik)
    }
}
