import MapLibre
import UIKit

/// Trafik: İBB verisinin ~1 km'lik kareleri oyun saatine göre soluk yeşil / sarı / turuncu / kırmızı.
/// Akıcı yerler çok hafif, sıkışık yerler daha belirgin boyanır; harita kalabalıklaşmaz.
enum TrafikKatmani {
    static let katmanAdi = "trafik"

    static let renkler: [TrafikSinifi: UIColor] = [
        .akici: UIColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1),
        .yavas: UIColor(red: 1.00, green: 0.80, blue: 0.00, alpha: 1),
        .yogun: UIColor(red: 1.00, green: 0.55, blue: 0.10, alpha: 1),
        .sikisik: UIColor(red: 0.93, green: 0.20, blue: 0.20, alpha: 1),
    ]
    static let opaklik: [TrafikSinifi: Double] = [.akici: 0.10, .yavas: 0.30, .yogun: 0.38, .sikisik: 0.46]

    static func ekle(_ style: MLNStyle) {
        let kaynak = MLNShapeSource(identifier: katmanAdi, shape: nil, options: nil)
        style.addSource(kaynak)
        let katman = MLNFillStyleLayer(identifier: katmanAdi, source: kaynak)

        var renk: [NSExpression: NSExpression] = [:]
        var saydam: [NSExpression: NSExpression] = [:]
        for (sinif, r) in renkler {
            renk[NSExpression(forConstantValue: sinif.rawValue)] = NSExpression(forConstantValue: r)
            saydam[NSExpression(forConstantValue: sinif.rawValue)] = NSExpression(forConstantValue: opaklik[sinif]!)
        }
        katman.fillColor = NSExpression(forMLNMatchingKey: NSExpression(forKeyPath: "sinif"), in: renk,
                                        default: NSExpression(forConstantValue: UIColor.clear))
        katman.fillOpacity = NSExpression(forMLNMatchingKey: NSExpression(forKeyPath: "sinif"), in: saydam,
                                          default: NSExpression(forConstantValue: 0))
        katman.minimumZoomLevel = Float(OyunKatmanlari.gecisBasi)

        // İlçe renklerinin üstünde, sınır çizgilerinin ve suyun altında.
        if let sinir = style.layer(withIdentifier: "il-sinir") {
            style.insertLayer(katman, below: sinir)
        } else {
            style.addLayer(katman)
        }
    }

    static func guncelle(_ style: MLNStyle, _ veri: TrafikVerisi?) {
        guard let kaynak = style.source(withIdentifier: katmanAdi) as? MLNShapeSource else { return }
        guard let veri else {
            kaynak.shape = nil
            return
        }
        let kareler: [MLNPolygonFeature] = veri.kareler.compactMap { gh, oran in
            guard let k = Geohash.kutu(gh) else { return nil }
            var kose = [
                CLLocationCoordinate2D(latitude: k.guney, longitude: k.bati),
                CLLocationCoordinate2D(latitude: k.guney, longitude: k.dogu),
                CLLocationCoordinate2D(latitude: k.kuzey, longitude: k.dogu),
                CLLocationCoordinate2D(latitude: k.kuzey, longitude: k.bati),
                CLLocationCoordinate2D(latitude: k.guney, longitude: k.bati),
            ]
            let p = MLNPolygonFeature(coordinates: &kose, count: UInt(kose.count))
            p.attributes = ["sinif": TrafikSinifi(oran: oran).rawValue]
            return p
        }
        kaynak.shape = MLNShapeCollectionFeature(shapes: kareler)
    }

    static func goster(_ style: MLNStyle, _ acik: Bool) {
        style.layer(withIdentifier: katmanAdi)?.isVisible = acik
    }
}

/// Geohash (İBB trafik verisinin kare kodu) → enlem/boylam kutusu.
enum Geohash {
    private static let alfabe = Array("0123456789bcdefghjkmnpqrstuvwxyz")
    private static let degerler: [Character: Int] =
        Dictionary(uniqueKeysWithValues: alfabe.enumerated().map { ($1, $0) })

    struct Kutu { let guney, bati, kuzey, dogu: Double }

    static func kutu(_ kod: String) -> Kutu? {
        var enl = (-90.0, 90.0), boy = (-180.0, 180.0)
        var boylamSirasi = true
        for c in kod {
            guard let d = degerler[c] else { return nil }
            for bit in stride(from: 4, through: 0, by: -1) {
                let bir = (d >> bit) & 1 == 1
                if boylamSirasi {
                    let orta = (boy.0 + boy.1) / 2
                    if bir { boy.0 = orta } else { boy.1 = orta }
                } else {
                    let orta = (enl.0 + enl.1) / 2
                    if bir { enl.0 = orta } else { enl.1 = orta }
                }
                boylamSirasi.toggle()
            }
        }
        return Kutu(guney: enl.0, bati: boy.0, kuzey: enl.1, dogu: boy.1)
    }
}
