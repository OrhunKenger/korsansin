import CoreLocation
import Foundation

/// Bir rotada, yola çıkıştan bu yana geçen oyun dakikasına göre arabanın yeri ve yönü.
/// Süreler sunucudan gelir (her parça İBB trafiğine göre); telefon sadece aradaki yeri bulur.
struct RotaIzleyici {
    let koordinatlar: [CLLocationCoordinate2D]
    private let birikimliDk: [Double]  // her noktaya varış dakikası
    private let birikimliM: [Double]  // her noktaya kadar metre
    let toplamDk: Double
    let toplamM: Double

    init(_ rota: Rota) {
        koordinatlar = rota.koordinatlar
        var dk: [Double] = [0], m: [Double] = [0]
        for i in 0..<max(0, koordinatlar.count - 1) {
            dk.append(dk[i] + (i < rota.sureler.count ? rota.sureler[i] : 0))
            m.append(m[i] + Self.mesafe(koordinatlar[i], koordinatlar[i + 1]))
        }
        birikimliDk = dk
        birikimliM = m
        toplamDk = dk.last ?? 0
        toplamM = m.last ?? 0
    }

    struct An {
        let konum: CLLocationCoordinate2D
        let yon: Double  // derece, kuzeyden saat yönünde
        let ilerleme: Double  // 0…1, mesafeye göre (yol çizgisinde geçilen kısım)
        let bitti: Bool
    }

    func an(_ dakika: Double) -> An {
        guard koordinatlar.count >= 2 else {
            return An(konum: koordinatlar.first ?? .init(), yon: 0, ilerleme: 1, bitti: true)
        }
        let d = min(max(dakika, 0), toplamDk)
        // İkili arama: d'nin düştüğü parça.
        var alt = 0, ust = birikimliDk.count - 1
        while ust - alt > 1 {
            let orta = (alt + ust) / 2
            if birikimliDk[orta] <= d { alt = orta } else { ust = orta }
        }
        let parcaDk = birikimliDk[ust] - birikimliDk[alt]
        let t = parcaDk > 0 ? (d - birikimliDk[alt]) / parcaDk : 1
        let a = koordinatlar[alt], b = koordinatlar[ust]
        let konum = CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                           longitude: a.longitude + (b.longitude - a.longitude) * t)
        let metre = birikimliM[alt] + (birikimliM[ust] - birikimliM[alt]) * t
        return An(konum: konum, yon: yon(parca: alt), ilerleme: toplamM > 0 ? metre / toplamM : 1,
                  bitti: dakika >= toplamDk)
    }

    /// Parçanın yönü; çok kısa parçalarda bir sonraki anlamlı parçaya bakılır.
    private func yon(parca: Int) -> Double {
        var i = parca
        while i < koordinatlar.count - 1 {
            if Self.mesafe(koordinatlar[i], koordinatlar[i + 1]) > 2 {
                return Self.kerteriz(koordinatlar[i], koordinatlar[i + 1])
            }
            i += 1
        }
        return parca > 0 ? Self.kerteriz(koordinatlar[parca - 1], koordinatlar[parca]) : 0
    }

    static func mesafe(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    static func kerteriz(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let r = Double.pi / 180
        let e1 = a.latitude * r, e2 = b.latitude * r, db = (b.longitude - a.longitude) * r
        let y = sin(db) * cos(e2)
        let x = cos(e1) * sin(e2) - sin(e1) * cos(e2) * cos(db)
        return (atan2(y, x) / r + 360).truncatingRemainder(dividingBy: 360)
    }
}
