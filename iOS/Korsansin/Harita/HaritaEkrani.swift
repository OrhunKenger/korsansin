import MapLibre
import SwiftUI

// MARK: - Ekran

/// Ana harita ekranı: renkli siyasi harita.
/// Türkiye → (İstanbul'a dokun) → İstanbul ilçeleri → (ilçeye dokun) → ilçe.
struct HaritaEkrani: View {
    @StateObject private var durum = HaritaDurumu()

    var body: some View {
        ZStack(alignment: .top) {
            HaritaGorunumu(ayarlar: .varsayilan, durum: durum)
                .ignoresSafeArea()

            SeviyeBasligi(durum: durum)
                .padding(.top, 8)

            if let mesaj = durum.mesaj {
                VStack {
                    Spacer()
                    Text(mesaj)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                        .padding(.bottom, 40)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button { durum.arabayaGit?() } label: {
                        Image(systemName: "car.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 54, height: 54)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 0.5))
                            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, durum.seciliYer == nil ? 28 : 120)
                }
            }

            if let yer = durum.seciliYer {
                VStack {
                    Spacer()
                    YerKarti(yer: yer) { durum.seciliYer = nil }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: durum.mesaj)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: durum.seviye)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: durum.seciliYer)
    }
}

/// Bir yere dokununca alttan açılan cam kart: ne olduğu.
struct YerKarti: View {
    let yer: SeciliYer
    let kapat: () -> Void

    var body: some View {
        let tur = OyunKatmanlari.yerTuru(yer.tur)
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color(tur?.renk ?? .systemGray))
                Image(systemName: tur?.simge ?? "mappin")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(yer.ad.isEmpty ? (tur?.ad ?? "") : yer.ad)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .lineLimit(2)
                Text(tur?.ad ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)

            Button(action: kapat) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(.thinMaterial, in: Circle())
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.15), radius: 20, y: 8)
    }
}

struct SeciliYer: Equatable {
    let ad: String
    let tur: String
}

/// Üstteki cam başlık: hangi seviyedeyiz, geri dönüş.
struct SeviyeBasligi: View {
    @ObservedObject var durum: HaritaDurumu

    var body: some View {
        HStack(spacing: 8) {
            if durum.seviye != .turkiye {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .transition(.scale.combined(with: .opacity))
            }
            Text(durum.seviye.baslik)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .contentTransition(.opacity)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.10), radius: 14, y: 5)
        .contentShape(Capsule())
        .onTapGesture { durum.geri() }
    }
}

// MARK: - Durum

enum HaritaSeviyesi: Equatable {
    case turkiye
    case il(String)
    case ilce(il: String, ilce: String)

    var baslik: String {
        switch self {
        case .turkiye: return "Türkiye"
        case .il(let ad): return ad
        case .ilce(_, let ad): return ad
        }
    }
}

@MainActor
final class HaritaDurumu: ObservableObject {
    @Published var seviye: HaritaSeviyesi = .turkiye
    @Published var mesaj: String?
    @Published var seciliYer: SeciliYer?

    /// Haritayı bir kutuya yaklaştırır (Koordinatör bağlar).
    var kutuyaGit: ((MLNCoordinateBounds) -> Void)?
    /// Kamerayı arabaya götürür ("arabama dön").
    var arabayaGit: (() -> Void)?
    var ilKutulari: [String: MLNCoordinateBounds] = [:]
    var turkiyeKutusu = MLNCoordinateBounds(
        sw: CLLocationCoordinate2D(latitude: 35.8, longitude: 25.6),
        ne: CLLocationCoordinate2D(latitude: 42.2, longitude: 44.9))

    private var mesajGorevi: Task<Void, Never>?

    func geri() {
        switch seviye {
        case .turkiye:
            break
        case .il:
            seviye = .turkiye
            kutuyaGit?(turkiyeKutusu)
        case .ilce(let il, _):
            seviye = .il(il)
            if let k = ilKutulari[il] { kutuyaGit?(k) }
        }
    }

    func goster(_ metin: String) {
        mesaj = metin
        mesajGorevi?.cancel()
        mesajGorevi = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.mesaj = nil }
        }
    }
}

// MARK: - Ayarlar

/// Haritanın ayarları; ileride sunucudan gelecek.
struct HaritaAyarlari {
    /// Şimdilik oynanabilen iller.
    let acikIller: Set<String>
    /// Türkiye seviyesinden il seviyesine geçiş yakınlığı.
    let ilSeviyesiYakinlik: Double
    /// Haritanın merkezi bu sınırların dışına kaydırılamaz (Türkiye).
    let sinirGuney: Double
    let sinirBati: Double
    let sinirKuzey: Double
    let sinirDogu: Double
    /// En fazla bu kadar uzaklaşılabilir (Türkiye'nin tamamı sığar).
    let enUzakYakinlik: Double
    /// Bir yere dokununca en az bu kadar yakınlaşılır.
    let yerYakinligi: Double
    /// Arabanın başladığı yer (ilk sürümde geçici: Kadıköy).
    let aracBaslangic: CLLocationCoordinate2D
    /// "Arabama dön" ile kameranın yakınlığı.
    let aracYakinligi: Double

    static let varsayilan = HaritaAyarlari(
        acikIller: ["İstanbul"],
        ilSeviyesiYakinlik: 7.5,
        sinirGuney: 35.8,
        sinirBati: 25.6,
        sinirKuzey: 42.2,
        sinirDogu: 44.9,
        enUzakYakinlik: 4.4,
        yerYakinligi: 15,
        aracBaslangic: CLLocationCoordinate2D(latitude: 40.9903, longitude: 29.0290),
        aracYakinligi: 15.5
    )
}

// MARK: - Harita

struct HaritaGorunumu: UIViewRepresentable {
    let ayarlar: HaritaAyarlari
    let durum: HaritaDurumu

    func makeCoordinator() -> Koordinator { Koordinator(ayarlar: ayarlar, durum: durum) }

    func makeUIView(context: Context) -> MLNMapView {
        let stil = Bundle.main.url(forResource: "harita-stili", withExtension: "json")
        let harita = MLNMapView(frame: .zero, styleURL: stil)
        harita.delegate = context.coordinator
        // Sadece kaydırma (sağa-sola, yukarı-aşağı) ve yakınlaştırma; döndürme ve eğme yok.
        harita.isRotateEnabled = false
        harita.isPitchEnabled = false
        harita.minimumZoomLevel = ayarlar.enUzakYakinlik
        harita.logoView.isHidden = true
        harita.compassView.isHidden = true
        harita.attributionButton.isHidden = false  // OpenStreetMap künyesi

        let dokunma = UITapGestureRecognizer(target: context.coordinator,
                                             action: #selector(Koordinator.dokunuldu(_:)))
        // Haritanın kendi çift dokunma (yakınlaştırma) hareketiyle çakışmasın.
        for g in harita.gestureRecognizers ?? [] where (g as? UITapGestureRecognizer)?.numberOfTapsRequired == 2 {
            dokunma.require(toFail: g)
        }
        harita.addGestureRecognizer(dokunma)

        context.coordinator.harita = harita
        durum.kutuyaGit = { [weak coordinator = context.coordinator] kutu in
            coordinator?.git(kutu)
        }
        durum.arabayaGit = { [weak coordinator = context.coordinator] in
            coordinator?.arabayaGit()
        }
        return harita
    }

    func updateUIView(_ uiView: MLNMapView, context: Context) {}

    final class Koordinator: NSObject, MLNMapViewDelegate {
        let ayarlar: HaritaAyarlari
        let durum: HaritaDurumu
        weak var harita: MLNMapView?
        private var ilkAcilis = true

        init(ayarlar: HaritaAyarlari, durum: HaritaDurumu) {
            self.ayarlar = ayarlar
            self.durum = durum
        }

        func git(_ kutu: MLNCoordinateBounds, animasyon: Bool = true) {
            guard let harita else { return }
            let ust = harita.safeAreaInsets.top + 70
            harita.setVisibleCoordinateBounds(
                kutu,
                edgePadding: UIEdgeInsets(top: ust, left: 16, bottom: 40, right: 16),
                animated: animasyon,
                completionHandler: nil)
        }

        func arabayaGit() {
            guard let harita else { return }
            harita.setCenter(ayarlar.aracBaslangic, zoomLevel: ayarlar.aracYakinligi, animated: true)
            Task { @MainActor in
                if case .turkiye = durum.seviye { durum.seviye = .il("İstanbul") }
            }
        }

        /// Merkez Türkiye sınırlarının dışına çıkacaksa hareketi engeller.
        func mapView(_ mapView: MLNMapView,
                     shouldChangeFrom oldCamera: MLNMapCamera,
                     to newCamera: MLNMapCamera) -> Bool {
            let m = newCamera.centerCoordinate
            return m.latitude >= ayarlar.sinirGuney && m.latitude <= ayarlar.sinirKuzey
                && m.longitude >= ayarlar.sinirBati && m.longitude <= ayarlar.sinirDogu
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            let kutular = OyunKatmanlari.ekle(style)
            AracKatmani.ekle(style, konum: ayarlar.aracBaslangic)
            Task { @MainActor in
                durum.ilKutulari = kutular
                if ilkAcilis {
                    ilkAcilis = false
                    git(durum.turkiyeKutusu, animasyon: false)
                }
            }
        }

        /// Elle uzaklaşınca başlık da bir üst seviyeye döner.
        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            let yakinlik = mapView.zoomLevel
            Task { @MainActor in
                if yakinlik < ayarlar.ilSeviyesiYakinlik, durum.seviye != .turkiye {
                    durum.seviye = .turkiye
                }
            }
        }

        @objc func dokunuldu(_ g: UITapGestureRecognizer) {
            guard let harita, g.state == .ended else { return }
            let nokta = g.location(in: harita)
            Task { @MainActor in
                // Önce oyunun yerleri: dokunulan yere yakınlaş, altta ne olduğunu göster.
                let alan = CGRect(x: nokta.x - 14, y: nokta.y - 14, width: 28, height: 28)
                let yerKatmanlari = Set(["yer-nokta"] + OyunKatmanlari.yerTurleri.map { "yer-\($0.tur)" })
                if harita.zoomLevel >= OyunKatmanlari.gecisSonu,
                   let yer = harita.visibleFeatures(in: alan, styleLayerIdentifiers: yerKatmanlari).first,
                   let tur = yer.attribute(forKey: "tur") as? String {
                    durum.seciliYer = SeciliYer(ad: (yer.attribute(forKey: "ad") as? String) ?? "", tur: tur)
                    harita.setCenter(yer.coordinate,
                                     zoomLevel: max(harita.zoomLevel, ayarlar.yerYakinligi),
                                     animated: true)
                    return
                }
                durum.seciliYer = nil

                switch durum.seviye {
                case .turkiye:
                    guard let il = harita.visibleFeatures(at: nokta, styleLayerIdentifiers: ["il-dolgu"]).first,
                          let ad = il.attribute(forKey: "ad") as? String else { return }
                    if ayarlar.acikIller.contains(ad), let kutu = durum.ilKutulari[ad] {
                        durum.seviye = .il(ad)
                        git(kutu)
                    } else {
                        durum.goster("\(ad) yakında açılacak")
                    }
                case .il(let il), .ilce(let il, _):
                    guard let ilce = harita.visibleFeatures(at: nokta, styleLayerIdentifiers: ["ilce-dolgu"]).first,
                          let ad = ilce.attribute(forKey: "ad") as? String,
                          let kutu = OyunKatmanlari.kutu(ilce) else { return }
                    durum.seviye = .ilce(il: il, ilce: ad)
                    git(kutu)
                }
            }
        }
    }
}

// MARK: - Oyun katmanları

/// Stilin üstüne eklenen kendi verilerimiz: iller, ilçeler, maske, adlar, oyunun yerleri.
enum OyunKatmanlari {
    /// Siyasi harita renkleri (renk numarası → renk). Komşular farklı numara alır.
    static let renkler: [UIColor] = [
        UIColor(red: 1.00, green: 0.70, blue: 0.65, alpha: 1),  // mercan
        UIColor(red: 1.00, green: 0.84, blue: 0.60, alpha: 1),  // kayısı
        UIColor(red: 1.00, green: 0.94, blue: 0.62, alpha: 1),  // limon
        UIColor(red: 0.72, green: 0.91, blue: 0.64, alpha: 1),  // nane
        UIColor(red: 0.78, green: 0.72, blue: 0.96, alpha: 1),  // lavanta
        UIColor(red: 0.97, green: 0.71, blue: 0.85, alpha: 1),  // pembe
        UIColor(red: 0.62, green: 0.89, blue: 0.82, alpha: 1),  // turkuaz
    ]

    struct YerTuru {
        let tur: String
        let ad: String
        let simge: String
        let renk: UIColor
    }

    static let yerTurleri: [YerTuru] = [
        YerTuru(tur: "karakol", ad: "Polis Karakolu", simge: "shield.fill", renk: .systemIndigo),
        YerTuru(tur: "avm", ad: "Alışveriş Merkezi", simge: "bag.fill", renk: .systemOrange),
        YerTuru(tur: "stadyum", ad: "Stadyum", simge: "sportscourt.fill", renk: .systemGreen),
        YerTuru(tur: "hastane", ad: "Devlet Hastanesi", simge: "cross.fill", renk: .systemRed),
        YerTuru(tur: "havalimani", ad: "Havalimanı", simge: "airplane", renk: .systemBlue),
    ]

    static func yerTuru(_ tur: String) -> YerTuru? { yerTurleri.first { $0.tur == tur } }

    /// İl seviyesinde yerler küçük noktadır; bu yakınlıktan sonra simgeye dönüşür.
    static let simgeBasi: Double = 11
    static let simgeSonu: Double = 11.8

    static let yaziRengi = UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
    static let disRengi = UIColor(red: 0.925, green: 0.925, blue: 0.937, alpha: 1)

    /// Türkiye → il geçişi bu yakınlık aralığında yumuşakça olur.
    static let gecisBasi: Double = 7.6
    static let gecisSonu: Double = 8.4

    static func kaynak(_ ad: String, _ style: MLNStyle) -> MLNShapeSource? {
        guard let url = Bundle.main.url(forResource: ad, withExtension: "geojson") else { return nil }
        let k = MLNShapeSource(identifier: ad, url: url, options: nil)
        style.addSource(k)
        return k
    }

    static func renkIfadesi() -> NSExpression {
        var cift: [NSExpression] = []
        for (i, r) in renkler.enumerated() {
            cift.append(NSExpression(forConstantValue: i))
            cift.append(NSExpression(forConstantValue: r))
        }
        return NSExpression(forMLNMatchingKey: NSExpression(forKeyPath: "renk"),
                            in: Dictionary(uniqueKeysWithValues: stride(from: 0, to: cift.count, by: 2).map { (cift[$0], cift[$0 + 1]) }),
                            default: NSExpression(forConstantValue: renkler[0]))
    }

    static func yakinlikla(_ duraklar: [Double: Double]) -> NSExpression {
        NSExpression(forMLNInterpolating: NSExpression.zoomLevelVariable, curveType: .linear, parameters: nil,
                     stops: NSExpression(forConstantValue: duraklar.mapKeys { NSNumber(value: $0) }))
    }

    /// Katmanları ekler; il adı → il kutusu sözlüğünü döner.
    @discardableResult
    static func ekle(_ style: MLNStyle) -> [String: MLNCoordinateBounds] {
        guard let arkaPlan = style.layer(withIdentifier: "arka-plan"),
              let su = style.layer(withIdentifier: "su"),
              let iller = kaynak("iller", style),
              let ilceler = kaynak("ilceler", style),
              let maske = kaynak("maske", style),
              let ilAdlari = kaynak("il_adlari", style),
              let ilceAdlari = kaynak("ilce_adlari", style),
              let yerler = kaynak("yerler", style)
        else { return [:] }

        // 1) Renkli dolgular: Türkiye seviyesinde iller, il seviyesinde ilçeler.
        let ilDolgu = MLNFillStyleLayer(identifier: "il-dolgu", source: iller)
        ilDolgu.fillColor = renkIfadesi()
        ilDolgu.fillOpacity = yakinlikla([gecisBasi: 1, gecisSonu: 0.35])
        style.insertLayer(ilDolgu, above: arkaPlan)

        let ilceDolgu = MLNFillStyleLayer(identifier: "ilce-dolgu", source: ilceler)
        ilceDolgu.fillColor = renkIfadesi()
        // İlçe seviyesine inip sokaklar çıkınca renk hafifler, yollar okunur.
        ilceDolgu.fillOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1, 11.5: 1, 13: 0.45])
        style.insertLayer(ilceDolgu, above: ilDolgu)

        // 2) Beyaz sınır çizgileri (siyasi harita gibi). Denizin altında kalır, kıyı temiz görünür.
        let ilSinir = MLNLineStyleLayer(identifier: "il-sinir", source: iller)
        ilSinir.lineColor = NSExpression(forConstantValue: UIColor.white)
        ilSinir.lineWidth = yakinlikla([5: 0.8, 8: 2.2, 12: 3])
        ilSinir.lineJoin = NSExpression(forConstantValue: "round")
        style.insertLayer(ilSinir, below: su)

        let ilceSinir = MLNLineStyleLayer(identifier: "ilce-sinir", source: ilceler)
        ilceSinir.lineColor = NSExpression(forConstantValue: UIColor.white)
        ilceSinir.lineWidth = yakinlikla([gecisBasi: 0.5, 10: 2, 13: 2.5])
        ilceSinir.lineOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1])
        ilceSinir.lineJoin = NSExpression(forConstantValue: "round")
        style.insertLayer(ilceSinir, below: su)

        // 3) Maske: Türkiye dışında hiçbir şey görünmez, tek düz renk.
        let maskeKatmani = MLNFillStyleLayer(identifier: "maske", source: maske)
        maskeKatmani.fillColor = NSExpression(forConstantValue: disRengi)
        style.addLayer(maskeKatmani)

        // 4) Adlar: Türkiye'de il adları, İstanbul'da ilçe adları.
        let ilAdi = MLNSymbolStyleLayer(identifier: "il-adi", source: ilAdlari)
        ilAdi.text = NSExpression(forKeyPath: "ad")
        ilAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Bold"])
        ilAdi.textFontSize = yakinlikla([4.4: 9, 7: 13])
        ilAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        ilAdi.textHaloColor = NSExpression(forConstantValue: UIColor.white.withAlphaComponent(0.85))
        ilAdi.textHaloWidth = NSExpression(forConstantValue: 1.4)
        ilAdi.textOpacity = yakinlikla([gecisBasi: 1, gecisSonu: 0])
        style.addLayer(ilAdi)

        // 5) Oyunun yerleri: İstanbul seviyesinde hepsi birden küçük renkli nokta,
        //    ilçeye yaklaşınca simgeye dönüşür.
        let nokta = MLNCircleStyleLayer(identifier: "yer-nokta", source: yerler)
        var turRenk: [NSExpression: NSExpression] = [:]
        for t in yerTurleri { turRenk[NSExpression(forConstantValue: t.tur)] = NSExpression(forConstantValue: t.renk) }
        nokta.circleColor = NSExpression(forMLNMatchingKey: NSExpression(forKeyPath: "tur"), in: turRenk,
                                         default: NSExpression(forConstantValue: UIColor.systemGray))
        nokta.circleRadius = yakinlikla([gecisSonu: 2.6, simgeSonu: 4.5])
        nokta.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
        nokta.circleStrokeWidth = yakinlikla([gecisSonu: 0.8, simgeSonu: 1.4])
        nokta.circleOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1, simgeBasi: 1, simgeSonu: 0])
        nokta.circleStrokeOpacity = nokta.circleOpacity
        style.addLayer(nokta)

        for t in yerTurleri {
            style.setImage(simgeResmi(t.simge, renk: t.renk), forName: "yer-\(t.tur)")
            let katman = MLNSymbolStyleLayer(identifier: "yer-\(t.tur)", source: yerler)
            katman.predicate = NSPredicate(format: "tur == %@", t.tur)
            katman.iconImageName = NSExpression(forConstantValue: "yer-\(t.tur)")
            katman.iconScale = yakinlikla([simgeBasi: 0.6, 14: 1])
            katman.iconAllowsOverlap = NSExpression(forConstantValue: true)
            katman.iconIgnoresPlacement = NSExpression(forConstantValue: true)
            katman.iconOpacity = yakinlikla([simgeBasi: 0, simgeSonu: 1])
            style.addLayer(katman)
        }

        let ilceAdi = MLNSymbolStyleLayer(identifier: "ilce-adi", source: ilceAdlari)
        ilceAdi.text = NSExpression(forKeyPath: "ad")
        ilceAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Bold"])
        ilceAdi.textFontSize = yakinlikla([gecisSonu: 11, 11: 15])
        ilceAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        ilceAdi.textHaloColor = NSExpression(forConstantValue: UIColor.white.withAlphaComponent(0.85))
        ilceAdi.textHaloWidth = NSExpression(forConstantValue: 1.4)
        ilceAdi.textOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1, 12.5: 1, 13.5: 0])
        ilceAdi.textAllowsOverlap = NSExpression(forConstantValue: true)
        style.addLayer(ilceAdi)

        let yerAdi = MLNSymbolStyleLayer(identifier: "yer-adi", source: yerler)
        yerAdi.text = NSExpression(forKeyPath: "ad")
        yerAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Regular"])
        yerAdi.textFontSize = NSExpression(forConstantValue: 11)
        yerAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        yerAdi.textHaloColor = NSExpression(forConstantValue: UIColor.white)
        yerAdi.textHaloWidth = NSExpression(forConstantValue: 1.5)
        yerAdi.textAnchor = NSExpression(forConstantValue: "top")
        yerAdi.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 1.3)))
        yerAdi.maximumTextWidth = NSExpression(forConstantValue: 8)
        yerAdi.minimumZoomLevel = 14
        style.addLayer(yerAdi)

        return ilKutulari()
    }

    /// iller.geojson'daki "kutu" alanından il adı → kutu.
    static func ilKutulari() -> [String: MLNCoordinateBounds] {
        guard let url = Bundle.main.url(forResource: "iller", withExtension: "geojson"),
              let veri = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: veri) as? [String: Any],
              let ozellikler = json["features"] as? [[String: Any]] else { return [:] }
        var sonuc: [String: MLNCoordinateBounds] = [:]
        for o in ozellikler {
            guard let p = o["properties"] as? [String: Any],
                  let ad = p["ad"] as? String,
                  let k = p["kutu"] as? [Double], k.count == 4 else { continue }
            sonuc[ad] = MLNCoordinateBounds(
                sw: CLLocationCoordinate2D(latitude: k[1], longitude: k[0]),
                ne: CLLocationCoordinate2D(latitude: k[3], longitude: k[2]))
        }
        return sonuc
    }

    /// Dokunulan bölgenin "kutu" alanı (batı, güney, doğu, kuzey).
    static func kutu(_ ozellik: MLNFeature) -> MLNCoordinateBounds? {
        guard let k = ozellik.attribute(forKey: "kutu") as? [Any], k.count == 4 else { return nil }
        let d = k.compactMap { ($0 as? NSNumber)?.doubleValue }
        guard d.count == 4 else { return nil }
        return MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: d[1], longitude: d[0]),
                                   ne: CLLocationCoordinate2D(latitude: d[3], longitude: d[2]))
    }

    /// Renkli daire içinde beyaz SF Symbol (iOS haritalarındaki yer simgeleri gibi).
    static func simgeResmi(_ ad: String, renk: UIColor) -> UIImage {
        let boyut = CGSize(width: 30, height: 30)
        return UIGraphicsImageRenderer(size: boyut).image { _ in
            let tam = CGRect(origin: .zero, size: boyut)
            UIColor.white.setFill()
            UIBezierPath(ovalIn: tam.insetBy(dx: 1, dy: 1)).fill()
            renk.setFill()
            UIBezierPath(ovalIn: tam.insetBy(dx: 3, dy: 3)).fill()
            let ayar = UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)
            if let simge = UIImage(systemName: ad, withConfiguration: ayar)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                let s = simge.size
                simge.draw(in: CGRect(x: (boyut.width - s.width) / 2, y: (boyut.height - s.height) / 2,
                                      width: s.width, height: s.height))
            }
        }
    }
}

private extension Dictionary {
    func mapKeys<T: Hashable>(_ f: (Key) -> T) -> [T: Value] {
        Dictionary<T, Value>(uniqueKeysWithValues: map { (f($0.key), $0.value) })
    }
}
