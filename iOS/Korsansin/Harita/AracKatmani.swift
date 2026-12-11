import MapLibre
import UIKit

/// Modelin üstten görseli: Assets "arac-<model id>-<renk>". Görseli olmayan model için nil.
enum AracGorseli {
    static func ad(modelId: Int, renk: String?) -> String? {
        let ad = "arac-\(modelId)-\(renk ?? "beyaz")"
        if UIImage(named: ad) != nil { return ad }
        let beyaz = "arac-\(modelId)-beyaz"
        return UIImage(named: beyaz) != nil ? beyaz : nil
    }
}

/// Oyuncunun arabası: haritada üstten görünen küçük bir araba, gittiği yöne döner.
enum AracKatmani {
    static let kaynakAdi = "arac"
    static let katmanAdi = "arac"

    /// Arabayı haritaya ekler (İstanbul seviyesinden itibaren görünür).
    static func ekle(_ style: MLNStyle, konum: CLLocationCoordinate2D, yon: Double = 0) {
        let kaynak = MLNShapeSource(identifier: kaynakAdi, features: [nokta(konum, yon)], options: nil)
        style.addSource(kaynak)
        style.setImage(arabaResmi(), forName: "arac")

        let katman = MLNSymbolStyleLayer(identifier: katmanAdi, source: kaynak)
        katman.iconImageName = NSExpression(forConstantValue: "arac")
        katman.iconRotation = NSExpression(forKeyPath: "yon")
        katman.iconRotationAlignment = NSExpression(forConstantValue: "map")
        katman.iconAllowsOverlap = NSExpression(forConstantValue: true)
        katman.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        katman.iconScale = OyunKatmanlari.yakinlikla([OyunKatmanlari.gecisSonu: 0.6, 13: 0.9, 16: 1.25])
        katman.iconOpacity = OyunKatmanlari.yakinlikla([OyunKatmanlari.gecisBasi: 0, OyunKatmanlari.gecisSonu: 1])
        style.addLayer(katman)  // en üstte
    }

    /// Oyuncunun arabası yokken haritada araba değil, yürüyen insan simgesi görünür (dönmez).
    nonisolated(unsafe) private(set) static var yaya = false  // sadece ana iş parçacığından (harita karesi)

    /// Kiralanan arabanın görseline geçer (nil: varsayılan araba); `yaya` ise insan simgesine.
    static func gorselDegistir(_ style: MLNStyle, ad: String?, yaya: Bool = false) {
        self.yaya = yaya
        style.setImage(yaya ? yayaResmi() : arabaResmi(ad), forName: "arac")
    }

    /// Arabasız oyuncu: beyaz daire, sarı kenar, içinde yürüyen insan.
    static func yayaResmi() -> UIImage {
        let cap: CGFloat = 26, pay: CGFloat = 6
        let tuval = CGSize(width: cap + pay * 2, height: cap + pay * 2)
        return UIGraphicsImageRenderer(size: tuval).image { c in
            let daire = CGRect(x: pay, y: pay, width: cap, height: cap)
            c.cgContext.setShadow(offset: CGSize(width: 0, height: 2), blur: 5,
                                  color: UIColor.black.withAlphaComponent(0.4).cgColor)
            UIColor.white.setFill()
            UIBezierPath(ovalIn: daire).fill()
            c.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
            Renkler.anaUI.setStroke()
            let kenar = UIBezierPath(ovalIn: daire.insetBy(dx: 1.25, dy: 1.25))
            kenar.lineWidth = 2.5
            kenar.stroke()
            let ayar = UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)
            if let s = UIImage(systemName: "figure.walk", withConfiguration: ayar)?
                .withTintColor(.black, renderingMode: .alwaysOriginal) {
                s.draw(at: CGPoint(x: daire.midX - s.size.width / 2, y: daire.midY - s.size.height / 2))
            }
        }
    }

    /// Arabanın yerini ve yönünü günceller (yolculukta her karede çağrılır).
    static func guncelle(_ style: MLNStyle, konum: CLLocationCoordinate2D, yon: Double) {
        (style.source(withIdentifier: kaynakAdi) as? MLNShapeSource)?.shape = nokta(konum, yon)
    }

    private static func nokta(_ konum: CLLocationCoordinate2D, _ yon: Double) -> MLNPointFeature {
        let n = MLNPointFeature()
        n.coordinate = konum
        n.attributes = ["yon": yaya ? 0 : yon]
        return n
    }

    /// Arabanın haritadaki boyutu (nokta). Görsel: Assets "araba" (Nano Banana 3, şeffaf PNG).
    static let arabaBoyutu = CGSize(width: 19, height: 38)

    /// Görselin altına yumuşak gölge eklenmiş hâli; görsel yoksa kodla çizilen araba.
    static func arabaResmi(_ ad: String? = nil) -> UIImage {
        guard let gorsel = UIImage(named: ad ?? "araba") ?? UIImage(named: "araba") else { return cizilmisAraba() }
        let pay: CGFloat = 6
        // Boy sabit, en görselin oranından (modeller farklı genişlikte).
        let en = arabaBoyutu.height * gorsel.size.width / max(gorsel.size.height, 1)
        let tuval = CGSize(width: en + pay * 2, height: arabaBoyutu.height + pay * 2)
        return UIGraphicsImageRenderer(size: tuval).image { c in
            c.cgContext.setShadow(offset: CGSize(width: 0, height: 2.5), blur: 5,
                                  color: UIColor.black.withAlphaComponent(0.4).cgColor)
            gorsel.draw(in: CGRect(x: pay, y: pay, width: en, height: arabaBoyutu.height))
        }
    }

    /// Yedek: kodla çizilen üstten araba. Burnu yukarı bakar.
    static func cizilmisAraba() -> UIImage {
        let boyut = CGSize(width: 34, height: 52)
        return UIGraphicsImageRenderer(size: boyut).image { c in
            let g = c.cgContext
            let govde = CGRect(x: 7, y: 5, width: 20, height: 42)

            // Gölge
            g.setShadow(offset: CGSize(width: 0, height: 2), blur: 5,
                        color: UIColor.black.withAlphaComponent(0.35).cgColor)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: govde, cornerRadius: 7).fill()
            g.setShadow(offset: .zero, blur: 0, color: nil)

            // Dış çizgi
            UIColor(white: 0.15, alpha: 1).setStroke()
            let cizgi = UIBezierPath(roundedRect: govde, cornerRadius: 7)
            cizgi.lineWidth = 1.6
            cizgi.stroke()

            // Ön cam, arka cam, tavan
            let cam = UIColor(red: 0.16, green: 0.22, blue: 0.32, alpha: 1)
            cam.setFill()
            UIBezierPath(roundedRect: CGRect(x: 10, y: 14, width: 14, height: 7), cornerRadius: 2.5).fill()
            UIBezierPath(roundedRect: CGRect(x: 10.5, y: 35, width: 13, height: 5), cornerRadius: 2).fill()
            UIColor(white: 0.93, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 10.5, y: 22.5, width: 13, height: 11.5), cornerRadius: 2).fill()

            // Farlar
            UIColor(red: 1, green: 0.85, blue: 0.35, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 9, y: 6.5, width: 4, height: 3)).fill()
            UIBezierPath(ovalIn: CGRect(x: 21, y: 6.5, width: 4, height: 3)).fill()
        }
    }
}
