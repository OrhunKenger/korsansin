import MapLibre
import SwiftUI

/// Ana harita ekranı. Harita verisi OpenStreetMap, çizen motor MapLibre,
/// görünüm bizim sade tasarımımız (harita-stili.json + oyun katmanları).
struct HaritaEkrani: View {
    var body: some View {
        HaritaGorunumu(ayarlar: .varsayilan)
            .ignoresSafeArea()
    }
}

/// Haritanın ayarları; ileride sunucudan gelecek.
struct HaritaAyarlari {
    let merkezEnlem: Double
    let merkezBoylam: Double
    let yakinlik: Double
    /// Haritanın merkezi bu sınırların dışına kaydırılamaz (şimdilik Türkiye).
    let sinirGuney: Double
    let sinirBati: Double
    let sinirKuzey: Double
    let sinirDogu: Double
    /// En fazla bu kadar uzaklaşılabilir (Türkiye'nin tamamı sığar).
    let enUzakYakinlik: Double

    static let varsayilan = HaritaAyarlari(
        merkezEnlem: 41.03,
        merkezBoylam: 28.98,
        yakinlik: 9,
        sinirGuney: 35.8,
        sinirBati: 25.6,
        sinirKuzey: 42.2,
        sinirDogu: 44.9,
        enUzakYakinlik: 5
    )
}

struct HaritaGorunumu: UIViewRepresentable {
    let ayarlar: HaritaAyarlari

    func makeCoordinator() -> Koordinator { Koordinator(ayarlar: ayarlar) }

    func makeUIView(context: Context) -> MLNMapView {
        let stil = Bundle.main.url(forResource: "harita-stili", withExtension: "json")
        let harita = MLNMapView(frame: .zero, styleURL: stil)
        harita.delegate = context.coordinator
        harita.setCenter(
            CLLocationCoordinate2D(latitude: ayarlar.merkezEnlem, longitude: ayarlar.merkezBoylam),
            zoomLevel: ayarlar.yakinlik,
            animated: false
        )
        // Sadece kaydırma (sağa-sola, yukarı-aşağı) ve yakınlaştırma; döndürme ve eğme yok.
        harita.isRotateEnabled = false
        harita.isPitchEnabled = false
        harita.minimumZoomLevel = ayarlar.enUzakYakinlik
        harita.logoView.isHidden = true
        harita.compassView.isHidden = true
        // "© OpenStreetMap katkıda bulunanlar" bilgisi köşede görünür kalır.
        harita.attributionButton.isHidden = false
        return harita
    }

    func updateUIView(_ uiView: MLNMapView, context: Context) {}

    final class Koordinator: NSObject, MLNMapViewDelegate {
        let ayarlar: HaritaAyarlari

        init(ayarlar: HaritaAyarlari) { self.ayarlar = ayarlar }

        /// Merkez Türkiye sınırlarının dışına çıkacaksa hareketi engeller.
        func mapView(_ mapView: MLNMapView,
                     shouldChangeFrom oldCamera: MLNMapCamera,
                     to newCamera: MLNMapCamera) -> Bool {
            let m = newCamera.centerCoordinate
            return m.latitude >= ayarlar.sinirGuney && m.latitude <= ayarlar.sinirKuzey
                && m.longitude >= ayarlar.sinirBati && m.longitude <= ayarlar.sinirDogu
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            OyunKatmanlari.ekle(style)
        }
    }
}

/// Stilin üstüne eklenen kendi verilerimiz: Türkiye'nin karası,
/// İstanbul ilçe adları ve oyunun yerleri.
enum OyunKatmanlari {
    /// Yer türü → simge, renk ve hangi yakınlıktan itibaren görüneceği.
    struct YerTuru {
        let tur: String
        let simge: String
        let renk: UIColor
        let enAzYakinlik: Float
    }

    static let yerTurleri: [YerTuru] = [
        YerTuru(tur: "havalimani", simge: "airplane", renk: .systemBlue, enAzYakinlik: 8),
        YerTuru(tur: "hastane", simge: "cross.fill", renk: .systemRed, enAzYakinlik: 11),
        YerTuru(tur: "stadyum", simge: "sportscourt.fill", renk: .systemGreen, enAzYakinlik: 11),
        YerTuru(tur: "avm", simge: "bag.fill", renk: .systemOrange, enAzYakinlik: 12),
        YerTuru(tur: "karakol", simge: "shield.fill", renk: .systemIndigo, enAzYakinlik: 13),
    ]

    static let karaRengi = UIColor(red: 0.957, green: 0.953, blue: 0.937, alpha: 1)  // #F4F3EF
    static let yaziRengi = UIColor(red: 0.227, green: 0.227, blue: 0.247, alpha: 1)  // #3A3A3F
    static let disRengi = UIColor(red: 0.925, green: 0.925, blue: 0.937, alpha: 1)   // #ECECEF
    static let kenarRengi = UIColor(red: 0.780, green: 0.780, blue: 0.800, alpha: 1) // #C7C7CC

    static func ekle(_ style: MLNStyle) {
        guard
            let turkiyeURL = Bundle.main.url(forResource: "turkiye", withExtension: "geojson"),
            let maskeURL = Bundle.main.url(forResource: "maske", withExtension: "geojson"),
            let ilceURL = Bundle.main.url(forResource: "ilce_adlari", withExtension: "geojson"),
            let yerURL = Bundle.main.url(forResource: "yerler", withExtension: "geojson"),
            let arkaPlan = style.layer(withIdentifier: "arka-plan"),
            let ilAdi = style.layer(withIdentifier: "il-adi")
        else { return }

        // 1) Türkiye'nin karası.
        let turkiye = MLNShapeSource(identifier: "turkiye", url: turkiyeURL, options: nil)
        style.addSource(turkiye)
        let kara = MLNFillStyleLayer(identifier: "turkiye-kara", source: turkiye)
        kara.fillColor = NSExpression(forConstantValue: karaRengi)
        style.insertLayer(kara, above: arkaPlan)

        // 2) Maske: Türkiye dışında hiçbir şey (yol, sınır, yazı, deniz) görünmez,
        //    her yer tek düz renk. Türkiye ekranda bir ada gibi durur.
        let maske = MLNShapeSource(identifier: "maske", url: maskeURL, options: nil)
        style.addSource(maske)
        let maskeKatmani = MLNFillStyleLayer(identifier: "maske", source: maske)
        maskeKatmani.fillColor = NSExpression(forConstantValue: disRengi)
        style.insertLayer(maskeKatmani, below: ilAdi)
        let kiyi = MLNLineStyleLayer(identifier: "turkiye-kenar", source: turkiye)
        kiyi.lineColor = NSExpression(forConstantValue: kenarRengi)
        kiyi.lineWidth = NSExpression(forConstantValue: 1)
        style.insertLayer(kiyi, below: ilAdi)

        // 3) İstanbul ilçe adları: sadece İstanbul seviyesinde.
        let ilceler = MLNShapeSource(identifier: "ilceler", url: ilceURL, options: nil)
        style.addSource(ilceler)
        let ilceAdi = MLNSymbolStyleLayer(identifier: "ilce-adi", source: ilceler)
        ilceAdi.text = NSExpression(forKeyPath: "ad")
        ilceAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Bold"])
        ilceAdi.textFontSize = NSExpression(forConstantValue: 13)
        ilceAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        ilceAdi.textHaloColor = NSExpression(forConstantValue: karaRengi)
        ilceAdi.textHaloWidth = NSExpression(forConstantValue: 1.5)
        ilceAdi.minimumZoomLevel = 8.5
        ilceAdi.maximumZoomLevel = 13
        style.addLayer(ilceAdi)

        // 4) Oyunun yerleri: her tür kendi simgesiyle, kendi yakınlığından itibaren.
        let yerler = MLNShapeSource(identifier: "yerler", url: yerURL, options: nil)
        style.addSource(yerler)
        for t in yerTurleri {
            style.setImage(simgeResmi(t.simge, renk: t.renk), forName: "yer-\(t.tur)")
            let katman = MLNSymbolStyleLayer(identifier: "yer-\(t.tur)", source: yerler)
            katman.predicate = NSPredicate(format: "tur == %@", t.tur)
            katman.iconImageName = NSExpression(forConstantValue: "yer-\(t.tur)")
            katman.minimumZoomLevel = t.enAzYakinlik
            style.addLayer(katman)
        }

        // Yer adları sadece çok yakından.
        let yerAdi = MLNSymbolStyleLayer(identifier: "yer-adi", source: yerler)
        yerAdi.text = NSExpression(forKeyPath: "ad")
        yerAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Regular"])
        yerAdi.textFontSize = NSExpression(forConstantValue: 11)
        yerAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        yerAdi.textHaloColor = NSExpression(forConstantValue: UIColor.white)
        yerAdi.textHaloWidth = NSExpression(forConstantValue: 1.5)
        yerAdi.textAnchor = NSExpression(forConstantValue: "top")
        yerAdi.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 1.2)))
        yerAdi.maximumTextWidth = NSExpression(forConstantValue: 8)
        yerAdi.minimumZoomLevel = 14.5
        style.addLayer(yerAdi)
    }

    /// Renkli daire içinde beyaz SF Symbol (iOS haritalarındaki yer simgeleri gibi).
    static func simgeResmi(_ ad: String, renk: UIColor) -> UIImage {
        let boyut = CGSize(width: 26, height: 26)
        return UIGraphicsImageRenderer(size: boyut).image { _ in
            let daire = UIBezierPath(ovalIn: CGRect(origin: .zero, size: boyut).insetBy(dx: 1, dy: 1))
            UIColor.white.setFill()
            daire.fill()
            renk.setFill()
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: boyut).insetBy(dx: 2.5, dy: 2.5)).fill()
            let ayar = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            if let simge = UIImage(systemName: ad, withConfiguration: ayar)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                let s = simge.size
                simge.draw(in: CGRect(x: (boyut.width - s.width) / 2, y: (boyut.height - s.height) / 2,
                                      width: s.width, height: s.height))
            }
        }
    }
}
