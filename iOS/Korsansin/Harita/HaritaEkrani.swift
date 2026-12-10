import MapLibre
import SwiftUI

/// Ana harita ekranı. Harita verisi OpenStreetMap, çizen motor MapLibre.
struct HaritaEkrani: View {
    var body: some View {
        HaritaGorunumu(ayarlar: .varsayilan)
            .ignoresSafeArea()
    }
}

/// Haritanın ayarları; ileride sunucudan gelecek.
struct HaritaAyarlari {
    let stilAdresi: URL
    let merkezEnlem: Double
    let merkezBoylam: Double
    let yakinlik: Double

    /// İstanbul'un tamamı görünür. Stil: OpenFreeMap "positron"
    /// (OpenStreetMap verisi, ücretsiz, açık renkli).
    static let varsayilan = HaritaAyarlari(
        stilAdresi: URL(string: "https://tiles.openfreemap.org/styles/positron")!,
        merkezEnlem: 41.03,
        merkezBoylam: 28.98,
        yakinlik: 9
    )
}

struct HaritaGorunumu: UIViewRepresentable {
    let ayarlar: HaritaAyarlari

    func makeUIView(context: Context) -> MLNMapView {
        let harita = MLNMapView(frame: .zero, styleURL: ayarlar.stilAdresi)
        harita.setCenter(
            CLLocationCoordinate2D(latitude: ayarlar.merkezEnlem, longitude: ayarlar.merkezBoylam),
            zoomLevel: ayarlar.yakinlik,
            animated: false
        )
        harita.logoView.isHidden = true
        // "© OpenStreetMap katkıda bulunanlar" bilgisi köşede görünür kalır.
        harita.attributionButton.isHidden = false
        return harita
    }

    func updateUIView(_ uiView: MLNMapView, context: Context) {}
}
