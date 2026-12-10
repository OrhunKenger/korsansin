import MapLibre
import UIKit

/// Şoförlü ve boştaki arabalar: her biri kendi model ve renginde, üstünde şoförün yüzü (boştakinde park
/// işareti). Şoförlü araba sunucunun hesapladığı zamanlarla rotasında yürür; yolu ince, soluk çizilir.
/// Oyuncunun arabasının ve yolculuk çizgisinin altında durur.
@MainActor
final class FiloCizici {
    static let kaynakAdi = "filo"
    static let rotaKaynakAdi = "filo-rota"
    static let aracKatmani = "filo-arac"
    static let rozetKatmani = "filo-rozet"
    static let rotaKatmani = "filo-rota"
    static var dokunulanKatmanlar: Set<String> { [aracKatmani, rozetKatmani] }

    private var eklenenGorseller: Set<String> = []
    private var izleyiciler: [String: RotaIzleyici] = [:]
    private var yonler: [String: Double] = [:]
    /// Arabaların son çizildiği yer ("şoföre git" için).
    private(set) var konumlar: [String: CLLocationCoordinate2D] = [:]
    private var cizilenRota: String?
    private var cizilenRotaAcik: Bool?
    private var hareketsizAnahtar: String?
    private var yukleniyor: Set<String> = []

    static func ekle(_ style: MLNStyle) {
        let rotaKaynak = MLNShapeSource(identifier: rotaKaynakAdi, shape: nil, options: nil)
        let kaynak = MLNShapeSource(identifier: kaynakAdi, shape: nil, options: nil)
        [rotaKaynak, kaynak].forEach(style.addSource)

        let alt = style.layer(withIdentifier: "rota-yolculuk-kenar") ?? style.layer(withIdentifier: AracKatmani.katmanAdi)
        func ekle(_ katman: MLNStyleLayer) {
            if let alt { style.insertLayer(katman, below: alt) } else { style.addLayer(katman) }
        }

        let cizgi = MLNLineStyleLayer(identifier: rotaKatmani, source: rotaKaynak)
        cizgi.lineColor = NSExpression(forConstantValue: UIColor(white: 0.25, alpha: 1))
        cizgi.lineOpacity = OyunKatmanlari.yakinlikla([OyunKatmanlari.gecisBasi: 0, OyunKatmanlari.gecisSonu: 0.35])
        cizgi.lineWidth = OyunKatmanlari.yakinlikla([9: 1, 13: 2, 17: 3.5])
        cizgi.lineDashPattern = NSExpression(forConstantValue: [1.2, 1.6])
        cizgi.lineCap = NSExpression(forConstantValue: "round")
        cizgi.lineJoin = NSExpression(forConstantValue: "round")
        ekle(cizgi)

        let arac = MLNSymbolStyleLayer(identifier: aracKatmani, source: kaynak)
        arac.iconImageName = NSExpression(forKeyPath: "gorsel")
        arac.iconRotation = NSExpression(forKeyPath: "yon")
        arac.iconRotationAlignment = NSExpression(forConstantValue: "map")
        arac.iconAllowsOverlap = NSExpression(forConstantValue: true)
        arac.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        arac.iconScale = OyunKatmanlari.yakinlikla([OyunKatmanlari.gecisSonu: 0.55, 13: 0.8, 16: 1.1])
        arac.iconOpacity = OyunKatmanlari.yakinlikla([OyunKatmanlari.gecisBasi: 0, OyunKatmanlari.gecisSonu: 1])
        ekle(arac)

        let rozet = MLNSymbolStyleLayer(identifier: rozetKatmani, source: kaynak)
        rozet.iconImageName = NSExpression(forKeyPath: "rozet")
        rozet.iconAllowsOverlap = NSExpression(forConstantValue: true)
        rozet.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        rozet.iconOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: -26)))
        rozet.iconScale = OyunKatmanlari.yakinlikla([OyunKatmanlari.gecisSonu: 0.7, 13: 0.85, 16: 1])
        rozet.iconOpacity = OyunKatmanlari.yakinlikla([12: 0, 12.8: 1])
        ekle(rozet)

        style.setImage(rozetResmi(nil, harf: nil), forName: "rozet-bos")
    }

    /// Her karede: arabaların yeri; yolculuk değişince rota çizgisi.
    func ciz(_ style: MLNStyle, filo: [Kiralama], an: Date, oyun: OyunDeposu, rotaAcik: Bool) {
        // Hareket yoksa (bütün arabalar duruyor) kaynak sadece filo değişince yenilenir.
        let hareketli = filo.contains { $0.yolculuk.map { an < $0.bitisAn.addingTimeInterval(2) } ?? false }
        let anahtar = filo.map { "\($0.id)|\($0.kullanan ?? "")|\($0.yolculuk?.id ?? "")|\($0.sofor?.id ?? "")" }
            .joined(separator: ",")
        if !hareketli, anahtar == hareketsizAnahtar { return }
        hareketsizAnahtar = hareketli ? nil : anahtar

        var ozellikler: [MLNPointFeature] = []
        var rotalar: [MLNPolylineFeature] = []
        var rotaAnahtari = ""
        var yeniKonumlar: [String: CLLocationCoordinate2D] = [:]
        for k in filo {
            var konum = k.koordinat
            var yon = yonler[k.id] ?? 0
            if let y = k.yolculuk {
                let alisada = an < y.alisAn
                let rota = alisada ? y.alisaRota : y.yolculukRota
                let i = izleyici("\(y.id)|\(alisada)", rota)
                let a = i.an(oyun.gecenDakika(alisada ? y.baslangicAn : y.alisAn, an))
                konum = a.konum
                yon = a.yon
                if an < y.bitisAn {
                    rotaAnahtari += "\(y.id)|\(alisada),"
                    if rotaAcik, rota.noktalar.count >= 2 {
                        var noktalar = rota.koordinatlar
                        rotalar.append(MLNPolylineFeature(coordinates: &noktalar, count: UInt(noktalar.count)))
                    }
                }
            }
            guard let konum else { continue }
            yonler[k.id] = yon
            yeniKonumlar[k.id] = konum

            let n = MLNPointFeature()
            n.coordinate = konum
            n.attributes = ["id": k.id, "gorsel": gorselAdi(style, k), "rozet": rozetAdi(style, k), "yon": yon]
            ozellikler.append(n)
        }
        konumlar = yeniKonumlar
        (style.source(withIdentifier: Self.kaynakAdi) as? MLNShapeSource)?.shape =
            MLNShapeCollectionFeature(shapes: ozellikler)
        if rotaAnahtari != cizilenRota || rotaAcik != cizilenRotaAcik {
            cizilenRota = rotaAnahtari
            cizilenRotaAcik = rotaAcik
            (style.source(withIdentifier: Self.rotaKaynakAdi) as? MLNShapeSource)?.shape =
                MLNShapeCollectionFeature(shapes: rotalar)
            // Biten yolculukların izleyicileri atılır.
            let gecerli = Set(filo.compactMap { $0.yolculuk?.id })
            izleyiciler = izleyiciler.filter { gecerli.contains(String($0.key.split(separator: "|")[0])) }
        }
    }

    /// Stil yeniden yüklenince görseller yeniden eklenir.
    func stilYenilendi() {
        eklenenGorseller = []
        yukleniyor = []
        cizilenRota = nil
        cizilenRotaAcik = nil
        hareketsizAnahtar = nil
    }

    private func izleyici(_ anahtar: String, _ rota: Rota) -> RotaIzleyici {
        if let i = izleyiciler[anahtar] { return i }
        let i = RotaIzleyici(rota)
        izleyiciler[anahtar] = i
        return i
    }

    private func gorselAdi(_ style: MLNStyle, _ k: Kiralama) -> String {
        let ad = "filo-\(k.model.id)-\(k.renk ?? "beyaz")"
        if !eklenenGorseller.contains(ad) {
            eklenenGorseller.insert(ad)
            style.setImage(AracKatmani.arabaResmi(AracGorseli.ad(modelId: k.model.id, renk: k.renk)), forName: ad)
        }
        return ad
    }

    /// Şoförün yüz rozeti: önce baş harfli, yüz inince yüzlü.
    private func rozetAdi(_ style: MLNStyle, _ k: Kiralama) -> String {
        guard let s = k.sofor, k.soforlu else { return "rozet-bos" }
        let yuzAdi = "rozet-\(s.id)"
        if eklenenGorseller.contains(yuzAdi) { return yuzAdi }
        let harfAdi = "rozet-harf-\(s.id)"
        if !eklenenGorseller.contains(harfAdi) {
            eklenenGorseller.insert(harfAdi)
            style.setImage(Self.rozetResmi(nil, harf: String(s.ad.prefix(1))), forName: harfAdi)
        }
        if let adres = s.yuz, let url = URL(string: adres), !yukleniyor.contains(yuzAdi) {
            yukleniyor.insert(yuzAdi)
            Task { [weak self, weak style] in
                guard let veri = try? await URLSession.shared.data(from: url).0, let resim = UIImage(data: veri)
                else { return }
                guard let self, let style else { return }
                style.setImage(Self.rozetResmi(resim, harf: nil), forName: yuzAdi)
                self.eklenenGorseller.insert(yuzAdi)
                self.hareketsizAnahtar = nil
            }
        }
        return harfAdi
    }

    /// Yuvarlak rozet: yüz, baş harf ya da (ikisi de yoksa) park işareti.
    static func rozetResmi(_ yuz: UIImage?, harf: String?) -> UIImage {
        let boyut: CGFloat = 30
        let cerceve: CGFloat = 2.5
        return UIGraphicsImageRenderer(size: CGSize(width: boyut + 8, height: boyut + 8)).image { c in
            let g = c.cgContext
            let dis = CGRect(x: 4, y: 3, width: boyut, height: boyut)
            g.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 3, color: UIColor.black.withAlphaComponent(0.45).cgColor)
            (yuz == nil && harf == nil ? UIColor(white: 0.55, alpha: 1) : UIColor.white).setFill()
            UIBezierPath(ovalIn: dis).fill()
            g.setShadow(offset: .zero, blur: 0, color: nil)
            let ic = dis.insetBy(dx: cerceve, dy: cerceve)
            if let yuz {
                g.saveGState()
                UIBezierPath(ovalIn: ic).addClip()
                // Kare kırpılmış gibi ortala.
                let oran = max(ic.width / yuz.size.width, ic.height / yuz.size.height)
                let w = yuz.size.width * oran, h = yuz.size.height * oran
                yuz.draw(in: CGRect(x: ic.midX - w / 2, y: ic.midY - h / 2, width: w, height: h))
                g.restoreGState()
            } else if let harf {
                Renkler.anaUI.setFill()
                UIBezierPath(ovalIn: ic).fill()
                let yazi = NSAttributedString(string: harf, attributes: [
                    .font: UIFont.systemFont(ofSize: 14, weight: .heavy),
                    .foregroundColor: UIColor.black,
                ])
                let b = yazi.size()
                yazi.draw(at: CGPoint(x: ic.midX - b.width / 2, y: ic.midY - b.height / 2))
            } else {
                UIColor(white: 0.32, alpha: 1).setFill()
                UIBezierPath(ovalIn: ic).fill()
                let ayar = UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
                if let p = UIImage(systemName: "parkingsign", withConfiguration: ayar)?
                    .withTintColor(.white, renderingMode: .alwaysOriginal) {
                    p.draw(at: CGPoint(x: ic.midX - p.size.width / 2, y: ic.midY - p.size.height / 2))
                }
            }
        }
    }
}
