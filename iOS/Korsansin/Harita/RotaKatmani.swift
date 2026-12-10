import MapLibre
import UIKit

/// Yolculuğun haritadaki çizimi:
/// - Yolcuya giden yol: kesikli çizgi.
/// - Yolcuyla gidilen yol: kalın çizgi, beyaz kenarlı; her parça trafiğine göre renkli
///   (akıcı mavi, yavaş sarı, yoğun turuncu, sıkışık kırmızı).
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
        style.setImage(isaretResmi("key.fill", renk: OyunKatmanlari.rentacarRengi), forName: "isaret-sube")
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
        renkDuraklari = renkleriHesapla(y.yolculukRota)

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

    /// Şubeye gidiş: yol trafik renkleriyle, varışta anahtar iğnesi.
    static func cizGidis(_ style: MLNStyle, gidis: Gidis) {
        (style.source(withIdentifier: "rota-alisa") as? MLNShapeSource)?.shape = nil
        (style.source(withIdentifier: "rota-yolculuk") as? MLNShapeSource)?.shape = cizgi(gidis.rota.koordinatlar)
        renkDuraklari = renkleriHesapla(gidis.rota)
        let p = MLNPointFeature()
        p.coordinate = gidis.sube.koordinat
        p.attributes = ["tur": "isaret-sube"]
        (style.source(withIdentifier: "rota-isaretler") as? MLNShapeSource)?.shape =
            MLNShapeCollectionFeature(shapes: [p])
        ilerleme(style, 0)
    }

    /// Rotanın trafik renkleri: (başladığı mesafe oranı 0…1, renk); aynı renkli parçalar birleşik.
    private static var renkDuraklari: [(Double, UIColor)] = [(0, canliRenk)]

    static let trafikRenkleri: [TrafikSinifi: UIColor] = [
        .akici: canliRenk,
        .yavas: UIColor(red: 1.00, green: 0.78, blue: 0.00, alpha: 1),
        .yogun: UIColor(red: 1.00, green: 0.52, blue: 0.08, alpha: 1),
        .sikisik: UIColor(red: 0.90, green: 0.16, blue: 0.16, alpha: 1),
    ]

    private static func renkleriHesapla(_ rota: Rota) -> [(Double, UIColor)] {
        let k = rota.koordinatlar
        guard let oranlar = rota.oranlar, k.count >= 2 else { return [(0, canliRenk)] }
        var metre: [Double] = [0]
        for i in 0..<(k.count - 1) { metre.append(metre[i] + RotaIzleyici.mesafe(k[i], k[i + 1])) }
        let toplam = max(metre.last ?? 1, 1)
        var sonuc: [(Double, UIColor)] = []
        var sonSinif: TrafikSinifi?
        for i in 0..<min(oranlar.count, k.count - 1) {
            let sinif = TrafikSinifi(oran: oranlar[i])
            // Çok kısa parçalar renk değiştirmesin (titreşim olmasın): en az 150 m.
            if sinif != sonSinif, sonuc.isEmpty || metre[i] - (sonuc.last!.0 * toplam) > 150 {
                sonuc.append((metre[i] / toplam, trafikRenkleri[sinif]!))
                sonSinif = sinif
            }
        }
        return sonuc.isEmpty ? [(0, canliRenk)] : sonuc
    }

    /// Yolculuk çizgisinde geçilen kısmı soluklaştırır (0…1); kalan kısım trafik renginde.
    static func ilerleme(_ style: MLNStyle, _ deger: Double) {
        (style.layer(withIdentifier: "rota-yolculuk") as? MLNLineStyleLayer)?.lineGradient =
            ilerlemeIfadesi(deger, canli: canliRenk)
    }

    private static func ilerlemeIfadesi(_ deger: Double, canli: UIColor) -> NSExpression {
        let p = min(max(deger, 0.0001), 0.9999)
        // p'deki renk, sonra p'den sonra başlayan her trafik parçasının rengi.
        var duraklar: [NSNumber: UIColor] = [:]
        let simdiki = renkDuraklari.last(where: { $0.0 <= p })?.1 ?? canli
        duraklar[NSNumber(value: p)] = simdiki
        for (bas, renk) in renkDuraklari where bas > p && bas < 1 {
            duraklar[NSNumber(value: bas)] = renk
        }
        return NSExpression(forMLNStepping: NSExpression.lineProgressVariable,
                            from: NSExpression(forConstantValue: solukRenk),
                            stops: NSExpression(forConstantValue: duraklar))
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
