import CoreLocation
import Foundation

/// Bir noktanın hangi ilçede olduğunu ilceler.geojson sınırlarından bulur (önce kutu, sonra çokgen).
final class IlceBulucu {
    private struct Ilce {
        let ad: String
        let bati: Double, guney: Double, dogu: Double, kuzey: Double
        /// Her çokgenin halkaları ([boylam, enlem] noktaları); ilk halka dış sınır, kalanı delik.
        let cokgenler: [[[(Double, Double)]]]
    }

    private let ilceler: [Ilce]

    init() {
        guard let url = Bundle.main.url(forResource: "ilceler", withExtension: "geojson"),
              let veri = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: veri) as? [String: Any],
              let ozellikler = json["features"] as? [[String: Any]] else {
            ilceler = []
            return
        }
        ilceler = ozellikler.compactMap { o in
            guard let p = o["properties"] as? [String: Any],
                  let ad = p["ad"] as? String,
                  let k = p["kutu"] as? [Double], k.count == 4,
                  let g = o["geometry"] as? [String: Any],
                  let tur = g["type"] as? String,
                  let koordinatlar = g["coordinates"] as? [Any] else { return nil }
            let ham: [Any] = tur == "Polygon" ? [koordinatlar] : koordinatlar
            let cokgenler = ham.compactMap { cokgen -> [[(Double, Double)]]? in
                guard let halkalar = cokgen as? [[[Double]]] else { return nil }
                return halkalar.map { $0.compactMap { n in n.count >= 2 ? (n[0], n[1]) : nil } }
            }
            return Ilce(ad: ad, bati: k[0], guney: k[1], dogu: k[2], kuzey: k[3], cokgenler: cokgenler)
        }
    }

    func ilce(_ k: CLLocationCoordinate2D) -> String? {
        let x = k.longitude, y = k.latitude
        for i in ilceler where x >= i.bati && x <= i.dogu && y >= i.guney && y <= i.kuzey {
            for cokgen in i.cokgenler where Self.icinde(x, y, cokgen) { return i.ad }
        }
        return nil
    }

    /// Çift-tek kuralı: bütün halkalar birlikte sayılınca delikler kendiliğinden dışarıda kalır.
    private static func icinde(_ x: Double, _ y: Double, _ halkalar: [[(Double, Double)]]) -> Bool {
        var ic = false
        for h in halkalar where h.count > 2 {
            var j = h.count - 1
            for i in 0..<h.count {
                let (xi, yi) = h[i], (xj, yj) = h[j]
                if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi) + xi { ic.toggle() }
                j = i
            }
        }
        return ic
    }
}
