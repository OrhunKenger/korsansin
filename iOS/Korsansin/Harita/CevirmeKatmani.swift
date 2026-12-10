import MapLibre
import UIKit

/// Durağın haber verdiği çevirmeler: kırmızı-mavi yanıp sönen tepe lambası ve "19:00'a kadar".
/// Polis durdurunca arabanın olduğu noktada büyük çakar yanar.
enum CevirmeKatmani {
    static let kaynakAdi = "cevirme"
    static let simgeKatmani = "cevirme-simge"
    static let yaziKatmani = "cevirme-yazi"
    static var dokunulanKatmanlar: Set<String> { [simgeKatmani] }

    @MainActor private static var cizilenAnahtar: String?
    @MainActor private static var sonFaz = -1

    @MainActor
    static func ekle(_ style: MLNStyle) {
        cizilenAnahtar = nil
        sonFaz = -1
        let kaynak = MLNShapeSource(identifier: kaynakAdi, shape: nil, options: nil)
        style.addSource(kaynak)
        for faz in 0..<2 {
            style.setImage(resim(faz: faz, boyut: 30), forName: "cevirme-\(faz)")
            style.setImage(resim(faz: faz, boyut: 46), forName: "cevirme-buyuk-\(faz)")
        }

        let simge = MLNSymbolStyleLayer(identifier: simgeKatmani, source: kaynak)
        simge.iconImageName = simgeAdi(faz: 0)
        simge.iconAllowsOverlap = NSExpression(forConstantValue: true)
        simge.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        simge.iconScale = OyunKatmanlari.yakinlikla([9: 0.55, 12: 0.8, 15: 1])
        // Henüz kurulmamış çevirme soluk durur.
        simge.iconOpacity = NSExpression(format: "TERNARY(acik == 1, 1, 0.5)")

        let yazi = MLNSymbolStyleLayer(identifier: yaziKatmani, source: kaynak)
        yazi.text = NSExpression(forKeyPath: "etiket")
        yazi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Bold"])
        yazi.textFontSize = OyunKatmanlari.yakinlikla([10: 10, 14: 12])
        yazi.textColor = NSExpression(forConstantValue: UIColor(red: 0.85, green: 0.10, blue: 0.14, alpha: 1))
        yazi.textHaloColor = NSExpression(forConstantValue: UIColor.white)
        yazi.textHaloWidth = NSExpression(forConstantValue: 1.6)
        yazi.textAnchor = NSExpression(forConstantValue: "top")
        yazi.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 1.3)))
        yazi.textOptional = NSExpression(forConstantValue: true)
        yazi.minimumZoomLevel = 10.5

        // Arabanın altında, yerlerin üstünde.
        if let araba = style.layer(withIdentifier: AracKatmani.katmanAdi) {
            style.insertLayer(simge, below: araba)
            style.insertLayer(yazi, below: araba)
        } else {
            style.addLayer(simge)
            style.addLayer(yazi)
        }
    }

    /// Her karede çağrılır: liste değişince noktalar, yarım saniyede bir de lamba rengi yenilenir.
    @MainActor
    static func guncelle(_ style: MLNStyle, cevirmeler: [HaritaCevirmesi], durdurma: YolculukCevirmesi.Durdurma?) {
        let anahtar = cevirmeler.map { "\($0.id)\($0.acik)" }.joined(separator: ",") + "|\(durdurma?.an.timeIntervalSince1970 ?? 0)"
        if anahtar != cizilenAnahtar, let kaynak = style.source(withIdentifier: kaynakAdi) as? MLNShapeSource {
            cizilenAnahtar = anahtar
            var noktalar: [MLNPointFeature] = cevirmeler.map { c in
                let n = MLNPointFeature()
                n.coordinate = c.koordinat
                n.attributes = [
                    "id": c.id, "buyuk": 0, "sira": 0, "acik": c.acik ? 1 : 0,
                    "etiket": c.acik ? Bicim.saateKadar(c.bitis) : "\(c.baslangic) – \(c.bitis)",
                ]
                return n
            }
            if let d = durdurma {
                let n = MLNPointFeature()
                n.coordinate = d.koordinat
                n.attributes = ["id": "durdurma", "buyuk": 1, "sira": 1, "acik": 1, "etiket": ""]
                noktalar.append(n)
            }
            kaynak.shape = MLNShapeCollectionFeature(shapes: noktalar)
        }
        let faz = Int(Date().timeIntervalSinceReferenceDate * 2.5) % 2
        if faz != sonFaz, let katman = style.layer(withIdentifier: simgeKatmani) as? MLNSymbolStyleLayer {
            sonFaz = faz
            katman.iconImageName = simgeAdi(faz: faz)
        }
    }

    private static func simgeAdi(faz: Int) -> NSExpression {
        NSExpression(format: "TERNARY(buyuk == 1, %@, %@)", "cevirme-buyuk-\(faz)", "cevirme-\(faz)")
    }

    /// Yuvarlak tepe lambası: bir fazda kırmızı parlar, ötekinde mavi.
    private static func resim(faz: Int, boyut: CGFloat) -> UIImage {
        let pay: CGFloat = boyut * 0.35
        let tuval = CGSize(width: boyut + pay * 2, height: boyut + pay * 2)
        let kirmizi = UIColor(red: 1.0, green: 0.18, blue: 0.22, alpha: 1)
        let mavi = UIColor(red: 0.16, green: 0.42, blue: 1.0, alpha: 1)
        let parlak = faz == 0 ? kirmizi : mavi
        return UIGraphicsImageRenderer(size: tuval).image { c in
            let g = c.cgContext
            let daire = CGRect(x: pay, y: pay, width: boyut, height: boyut)
            // Hale
            g.setShadow(offset: .zero, blur: boyut * 0.45, color: parlak.withAlphaComponent(0.95).cgColor)
            parlak.setFill()
            UIBezierPath(ovalIn: daire).fill()
            g.setShadow(offset: .zero, blur: 0, color: nil)
            // İki yarım: sol kırmızı, sağ mavi; parlayan taraf dolu, öteki soluk.
            g.saveGState()
            UIBezierPath(ovalIn: daire.insetBy(dx: 2, dy: 2)).addClip()
            kirmizi.withAlphaComponent(faz == 0 ? 1 : 0.35).setFill()
            g.fill(CGRect(x: daire.minX, y: daire.minY, width: daire.width / 2, height: daire.height))
            mavi.withAlphaComponent(faz == 1 ? 1 : 0.35).setFill()
            g.fill(CGRect(x: daire.midX, y: daire.minY, width: daire.width / 2, height: daire.height))
            g.restoreGState()
            UIColor.white.setStroke()
            let kenar = UIBezierPath(ovalIn: daire.insetBy(dx: 1, dy: 1))
            kenar.lineWidth = 2
            kenar.stroke()
            let ayar = UIImage.SymbolConfiguration(pointSize: boyut * 0.42, weight: .bold)
            if let s = UIImage(systemName: "light.beacon.max.fill", withConfiguration: ayar)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                s.draw(at: CGPoint(x: daire.midX - s.size.width / 2, y: daire.midY - s.size.height / 2))
            }
        }
    }
}
