import MapLibre
import UIKit

/// Yolculuğun haritadaki çizimi:
/// - Yolcuya giden yol: kesikli çizgi.
/// - Yolcuyla gidilen yol: kalın mavi çizgi, beyaz kenarlı.
/// - Geçilen kısım soluklaşır (çizginin "ilerleme" değeriyle).
/// - Alış yerinde yolcu iğnesi, varışta bayrak.
enum RotaKatmani {
    static let canliRenk = UIColor(red: 0.04, green: 0.48, blue: 1.0, alpha: 1)  // iOS mavisi
    static let alisaRenk = UIColor(red: 0.30, green: 0.32, blue: 0.38, alpha: 1)
    static let solukRenk = UIColor(red: 0.62, green: 0.66, blue: 0.74, alpha: 0.55)

    static func ekle(_ style: MLNStyle) {
        let secenek: [MLNShapeSourceOption: Any] = [.lineDistanceMetrics: true]
        let alisa = MLNShapeSource(identifier: "rota-alisa", shape: nil, options: secenek)
        let yolculuk = MLNShapeSource(identifier: "rota-yolculuk", shape: nil, options: secenek)
        let isaretler = MLNShapeSource(identifier: "rota-isaretler", shape: nil, options: nil)
        [alisa, yolculuk, isaretler].forEach(style.addSource)

        let araba = style.layer(withIdentifier: AracKatmani.katmanAdi)
        func ekle(_ katman: MLNStyleLayer) {
            if let araba { style.insertLayer(katman, below: araba) } else { style.addLayer(katman) }
        }
        let genislik = { (taban: Double) in
            OyunKatmanlari.yakinlikla([9: taban * 0.45, 13: taban, 17: taban * 2.2])
        }

        // Yolculuk çizgisi: beyaz kenar + mavi.
        let kenar = MLNLineStyleLayer(identifier: "rota-yolculuk-kenar", source: yolculuk)
        kenar.lineColor = NSExpression(forConstantValue: UIColor.white)
        kenar.lineWidth = genislik(9)
        kenar.lineCap = NSExpression(forConstantValue: "round")
        kenar.lineJoin = NSExpression(forConstantValue: "round")
        ekle(kenar)

        let cizgi = MLNLineStyleLayer(identifier: "rota-yolculuk", source: yolculuk)
        cizgi.lineWidth = genislik(5.5)
        cizgi.lineCap = NSExpression(forConstantValue: "round")
        cizgi.lineJoin = NSExpression(forConstantValue: "round")
        cizgi.lineGradient = ilerlemeIfadesi(0, canli: canliRenk)
        ekle(cizgi)

        // Yolcuya giden yol: kesikli.
        let alisaCizgi = MLNLineStyleLayer(identifier: "rota-alisa", source: alisa)
        alisaCizgi.lineColor = NSExpression(forConstantValue: alisaRenk)
        alisaCizgi.lineWidth = genislik(4)
        alisaCizgi.lineDashPattern = NSExpression(forConstantValue: [0.1, 1.8])
        alisaCizgi.lineCap = NSExpression(forConstantValue: "round")
        alisaCizgi.lineJoin = NSExpression(forConstantValue: "round")
        ekle(alisaCizgi)

        // İğneler.
        style.setImage(isaretResmi("figure.wave", renk: UIColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1)),
                       forName: "isaret-alis")
        style.setImage(isaretResmi("flag.checkered", renk: UIColor(red: 1.0, green: 0.27, blue: 0.23, alpha: 1)),
                       forName: "isaret-varis")
        let isaret = MLNSymbolStyleLayer(identifier: "rota-isaretler", source: isaretler)
        isaret.iconImageName = NSExpression(forKeyPath: "tur")
        isaret.iconAnchor = NSExpression(forConstantValue: "bottom")
        isaret.iconAllowsOverlap = NSExpression(forConstantValue: true)
        isaret.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        isaret.iconScale = OyunKatmanlari.yakinlikla([9: 0.6, 13: 0.85, 16: 1])
        ekle(isaret)
    }

    /// Yolculuğa göre çizgileri ve iğneleri yeniden çizer (yolculuk değişince çağrılır).
    static func ciz(_ style: MLNStyle, yolculuk: Yolculuk?) {
        let alisa = style.source(withIdentifier: "rota-alisa") as? MLNShapeSource
        let yol = style.source(withIdentifier: "rota-yolculuk") as? MLNShapeSource
        let isaretler = style.source(withIdentifier: "rota-isaretler") as? MLNShapeSource
        guard let y = yolculuk else {
            alisa?.shape = nil
            yol?.shape = nil
            isaretler?.shape = nil
            return
        }
        let yolcuArabada = y.durum == "goturuluyor" || y.durum == "yolcu_arabada"
        alisa?.shape = yolcuArabada ? nil : cizgi(y.alisaRota.koordinatlar)
        yol?.shape = cizgi(y.yolculukRota.koordinatlar)

        var noktalar: [MLNPointFeature] = []
        if !yolcuArabada {
            let p = MLNPointFeature()
            p.coordinate = y.alis.koordinat
            p.attributes = ["tur": "isaret-alis"]
            noktalar.append(p)
        }
        let v = MLNPointFeature()
        v.coordinate = y.varis.koordinat
        v.attributes = ["tur": "isaret-varis"]
        noktalar.append(v)
        isaretler?.shape = MLNShapeCollectionFeature(shapes: noktalar)
        ilerleme(style, 0)
    }

    /// Yolculuk çizgisinde geçilen kısmı soluklaştırır (0…1).
    static func ilerleme(_ style: MLNStyle, _ deger: Double) {
        (style.layer(withIdentifier: "rota-yolculuk") as? MLNLineStyleLayer)?.lineGradient =
            ilerlemeIfadesi(deger, canli: canliRenk)
    }

    private static func ilerlemeIfadesi(_ deger: Double, canli: UIColor) -> NSExpression {
        let p = min(max(deger, 0.0001), 0.9999)
        return NSExpression(forMLNStepping: NSExpression.lineProgressVariable,
                            from: NSExpression(forConstantValue: solukRenk),
                            stops: NSExpression(forConstantValue: [NSNumber(value: p): canli]))
    }

    private static func cizgi(_ k: [CLLocationCoordinate2D]) -> MLNPolylineFeature? {
        guard k.count >= 2 else { return nil }
        var kopya = k
        return MLNPolylineFeature(coordinates: &kopya, count: UInt(kopya.count))
    }

    /// Damla biçimli iğne: renkli daire, içinde beyaz simge, altında sivri uç.
    static func isaretResmi(_ simge: String, renk: UIColor) -> UIImage {
        let boyut = CGSize(width: 40, height: 50)
        return UIGraphicsImageRenderer(size: boyut).image { c in
            let g = c.cgContext
            let daire = CGRect(x: 4, y: 3, width: 32, height: 32)
            let yol = UIBezierPath()
            yol.addArc(withCenter: CGPoint(x: 20, y: 19), radius: 16, startAngle: .pi * 0.75,
                       endAngle: .pi * 0.25, clockwise: true)
            yol.addLine(to: CGPoint(x: 20, y: 46))
            yol.close()
            g.setShadow(offset: CGSize(width: 0, height: 2), blur: 4,
                        color: UIColor.black.withAlphaComponent(0.3).cgColor)
            UIColor.white.setFill()
            yol.fill()
            g.setShadow(offset: .zero, blur: 0, color: nil)
            renk.setFill()
            UIBezierPath(ovalIn: daire.insetBy(dx: 2.5, dy: 2.5)).fill()
            let ayar = UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
            if let s = UIImage(systemName: simge, withConfiguration: ayar)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                s.draw(in: CGRect(x: daire.midX - s.size.width / 2, y: daire.midY - s.size.height / 2,
                                  width: s.size.width, height: s.size.height))
            }
        }
    }
}
