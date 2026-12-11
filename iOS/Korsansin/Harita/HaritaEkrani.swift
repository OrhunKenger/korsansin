import Combine
import MapLibre
import SwiftUI

// MARK: - Ekran

/// Ana harita ekranı: renkli siyasi harita.
/// Türkiye → (İstanbul'a dokun) → İstanbul ilçeleri → (ilçeye dokun) → ilçe.
struct HaritaEkrani: View {
    @StateObject private var durum = HaritaDurumu()
    @StateObject private var oyun = OyunDeposu()
    @Environment(\.scenePhase) private var sahne

    var body: some View {
        ZStack(alignment: .top) {
            HaritaGorunumu(ayarlar: .varsayilan, durum: durum, oyun: oyun)
                .ignoresSafeArea()

            UstSerit(harita: durum, oyun: oyun)

            VStack(spacing: 10) {
                Spacer()

                if let mesaj = durum.mesaj {
                    Text(mesaj)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .cam(Capsule())
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                HStack {
                    Spacer()
                    KatmanDugmesi(durum: durum)
                }

                HStack {
                    TelefonDugmesi(acik: $durum.telefonAcik)
                    Spacer()
                    Button { durum.arabayaGit?() } label: {
                        Image(systemName: "car.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 54, height: 54)
                            .cam(Circle(), etkilesimli: true)
                    }
                    .buttonStyle(BasmaStili())
                }

                if let id = durum.seciliFilo, let arac = oyun.durum?.filoListesi.first(where: { $0.id == id }) {
                    FiloKarti(arac: arac, oyun: oyun, harita: durum) { durum.seciliFilo = nil }
                        .id(id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let id = durum.seciliCevirme, let c = oyun.durum?.cevirmeler?.first(where: { $0.id == id }) {
                    CevirmeNoktasiKarti(cevirme: c) { durum.seciliCevirme = nil }
                        .id(id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let yer = durum.seciliYer {
                    Group {
                        if yer.tur == "rentacar", let subeId = yer.subeId {
                            SubeKarti(subeId: subeId, oyun: oyun, harita: durum) { durum.seciliYer = nil }
                                .id(subeId)
                        } else {
                            YerKarti(yer: yer) { durum.seciliYer = nil }
                        }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                OyunPaneli(oyun: oyun, harita: durum)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            if let rapor = oyun.durum?.gunRaporu {
                GunSonuKarti(rapor: rapor, oyun: oyun)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .zIndex(1)
            }

            TelefonKatmani(acik: $durum.telefonAcik, uygulama: $durum.telefonUygulamasi, oyun: oyun, harita: durum)
                .zIndex(2)

            BildirimBandi(oyun: oyun, harita: durum)
                .zIndex(3)

            SinematikOnur(oyun: oyun)
                .padding(.top, 64)
                .allowsHitTesting(false)
                .zIndex(3.5)

            if let sonuc = oyun.cevirmeSonucu {
                CevirmeSonucEkrani(bildirim: sonuc) {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { oyun.cevirmeSonucu = nil }
                }
                .id(sonuc.id)
                .transition(.opacity)
                .zIndex(4)
            }
        }
        .sheet(isPresented: $durum.onurAcik) {
            OnurSayfasiGorunumu(oyun: oyun)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(34)
                .presentationBackground(.black)
        }
        .sheet(item: $durum.subeSayfasi) { secim in
            SubeSayfasi(subeId: secim.id, oyun: oyun, harita: durum)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(34)
                .presentationBackground(.black)
        }
        .onChange(of: oyun.varilanSube) { _, sube in
            guard let sube else { return }
            oyun.varilanSube = nil
            durum.seciliYer = nil
            durum.subeSayfasi = SubeSecimi(id: sube.id)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: durum.mesaj)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: durum.seviye)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: durum.seciliYer)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: durum.seciliFilo)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: durum.seciliCevirme)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: oyun.cevirmeSonucu)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: oyun.durum?.gunRaporu)
        .task { await oyun.calis() }
        .onChange(of: sahne) { _, yeni in
            if yeni == .active { Task { await oyun.yenile() } }
        }
        .onChange(of: oyun.hata) { _, yeni in
            if let yeni { durum.goster(yeni.mesaj) }
        }
    }
}

/// Alt panel: oyunun o anki aşamasına göre bekleme, teklif ya da yolculuk.
struct OyunPaneli: View {
    @ObservedObject var oyun: OyunDeposu
    @ObservedObject var harita: HaritaDurumu

    var body: some View {
        Group {
            if let g = oyun.durum?.gidis {
                GidisPaneli(gidis: g, oyun: oyun)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let y = oyun.durum?.yolculuk {
                if y.durum == "teklif" {
                    TeklifKarti(yolculuk: y, oyun: oyun)
                        .id(y.id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if y.durduruldu, let d = y.cevirme?.durdurma {
                    CevirmeKarti(yolculuk: y, durdurma: d, oyun: oyun)
                        .id("\(y.id)-durdurma")
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    YolculukPaneli(yolculuk: y, oyun: oyun)
                        .id(y.id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            } else if let d = oyun.durum, d.kiralama == nil {
                ArabaYokHapi {
                    harita.telefonUygulamasi = "Kiralama"
                    harita.telefonAcik = true
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else if let d = oyun.durum, d.yolcuKaynagi?.hicbiri == true {
                YolcuGelmiyorHapi {
                    harita.telefonUygulamasi = "İnternet"
                    harita.telefonAcik = true
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else if oyun.durum != nil {
                BeklemeHapi()
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Bağlanıyor").font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 13)
                .cam(Capsule())
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: oyun.durum?.yolculuk?.id)
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: oyun.durum?.yolculuk?.durum)
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: oyun.durum?.gidis?.baslangicAn)
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: oyun.durum?.kiralama?.id)
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: oyun.durum?.yolcuKaynagi)
    }
}

/// Durak üyeliği de ŞAG müsaitliği de yoksa: yolcu gelmez; dokununca İnternet açılır.
struct YolcuGelmiyorHapi: View {
    let bul: () -> Void
    @State private var salla = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.fill.questionmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("Yolcu gelmiyor")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Button(action: bul) {
                Label("Durak bul", systemImage: "magnifyingglass")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Renkler.ana))
                    .scaleEffect(salla ? 1.06 : 1)
            }
            .buttonStyle(BasmaStili())
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .cam(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { salla = true }
        }
    }
}

/// Haritada çevirmeye dokununca: yeri, saati, haberi veren.
struct CevirmeNoktasiKarti: View {
    let cevirme: HaritaCevirmesi
    let kapat: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(LinearGradient(colors: [PolisRenk.kirmizi, PolisRenk.mavi], startPoint: .leading, endPoint: .trailing))
                Image(systemName: "light.beacon.max.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse)
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(cevirme.ad)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text(cevirme.acik ? Bicim.saateKadar(cevirme.bitis) : "\(cevirme.baslangic) – \(cevirme.bitis)")
                        .monospacedDigit()
                    Text("·")
                    Text(cevirme.haberci)
                        .lineLimit(1)
                }
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: kapat) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.white.opacity(0.1)))
            }
            .buttonStyle(BasmaStili())
        }
        .padding(14)
        .cam(RoundedRectangle(cornerRadius: 28, style: .continuous))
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
        .cam(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

struct SeciliYer: Equatable {
    let ad: String
    let tur: String
    var subeId: Int? = nil  // rent a car şubesi
}

struct SubeSecimi: Identifiable, Equatable { let id: Int }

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
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .cam(Capsule(), etkilesimli: true)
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
    /// Oyun içi telefon açık mı; açılınca hangi uygulamada (nil = ana ekran).
    @Published var telefonAcik = false
    @Published var telefonUygulamasi: String?
    /// Rent a car şubesinin arabaları (alttan açılan sayfa).
    @Published var subeSayfasi: SubeSecimi?
    /// Oyuncunun haritada kapattığı yer türleri; bir sonraki açılışta da hatırlanır.
    @Published var gizliTurler: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: "gizliYerTurleri") ?? []) {
        didSet { UserDefaults.standard.set(Array(gizliTurler), forKey: "gizliYerTurleri") }
    }

    /// Trafik katmanı açık mı (oyuncu seçer, hatırlanır; başta açık).
    @Published var trafikAcik: Bool = UserDefaults.standard.object(forKey: "trafikAcik") as? Bool ?? true {
        didSet { UserDefaults.standard.set(trafikAcik, forKey: "trafikAcik") }
    }

    /// Otoyollar haritada görünsün mü (oyuncu seçer, hatırlanır; başta açık).
    @Published var otoyolAcik: Bool = UserDefaults.standard.object(forKey: "otoyolAcik") as? Bool ?? true {
        didSet { UserDefaults.standard.set(otoyolAcik, forKey: "otoyolAcik") }
    }

    /// Şoförlü arabaların yolları haritada görünsün mü (oyuncu seçer, hatırlanır; başta açık).
    @Published var filoRotaAcik: Bool = UserDefaults.standard.object(forKey: "filoRotaAcik") as? Bool ?? true {
        didSet { UserDefaults.standard.set(filoRotaAcik, forKey: "filoRotaAcik") }
    }

    /// Haritada dokunulan şoförlü ya da boştaki araba (kiralama id).
    @Published var seciliFilo: String?
    /// Haritada dokunulan çevirme (id).
    @Published var seciliCevirme: String?
    /// Mesajlar açılınca doğrudan açılacak sohbet (durak id).
    @Published var mesajDurakId: Int?
    /// Onur sayfası açık mı.
    @Published var onurAcik = false

    /// Arabanın şu an bulunduğu ilçe: oradaki yerler hep görünür.
    @Published var arabaIlcesi: String?

    var seciliIlce: String? {
        if case .ilce(_, let ad) = seviye { return ad }
        return nil
    }

    /// Yerleri görünen ilçeler: arabanın ilçesi ve dokunulup açılan ilçe.
    var gorunenIlceler: [String] {
        var liste: [String] = []
        for i in [arabaIlcesi, seciliIlce] { if let i, !liste.contains(i) { liste.append(i) } }
        return liste
    }

    func turuDegistir(_ tur: String) {
        if gizliTurler.contains(tur) { gizliTurler.remove(tur) } else { gizliTurler.insert(tur) }
    }

    /// Haritayı bir kutuya yaklaştırır (Koordinatör bağlar).
    var kutuyaGit: ((MLNCoordinateBounds) -> Void)?
    /// Kamerayı arabaya götürür ("arabama dön").
    var arabayaGit: (() -> Void)?
    /// Kamerayı filodaki bir arabaya götürür ("şoföre git").
    var filoyaGit: ((String) -> Void)?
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
    /// Sunucudan konum gelene kadar arabanın gösterildiği yer.
    let aracBaslangic: CLLocationCoordinate2D
    /// "Arabama dön" ve yolculukta takip yakınlığı.
    let aracYakinligi: Double
    let takipYakinligi: Double

    static let varsayilan = HaritaAyarlari(
        acikIller: ["İstanbul"],
        ilSeviyesiYakinlik: 6.0,
        sinirGuney: 35.8,
        sinirBati: 25.6,
        sinirKuzey: 42.2,
        sinirDogu: 44.9,
        enUzakYakinlik: 4.4,
        yerYakinligi: 15,
        aracBaslangic: CLLocationCoordinate2D(latitude: 40.9903, longitude: 29.0290),
        aracYakinligi: 14.5,
        takipYakinligi: 14.5
    )
}

// MARK: - Harita

struct HaritaGorunumu: UIViewRepresentable {
    let ayarlar: HaritaAyarlari
    let durum: HaritaDurumu
    let oyun: OyunDeposu

    func makeCoordinator() -> Koordinator { Koordinator(ayarlar: ayarlar, durum: durum, oyun: oyun) }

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
        durum.filoyaGit = { [weak coordinator = context.coordinator] id in
            coordinator?.filoyaGit(id)
        }
        context.coordinator.baslat()
        return harita
    }

    func updateUIView(_ uiView: MLNMapView, context: Context) {}

    final class Koordinator: NSObject, MLNMapViewDelegate {
        let ayarlar: HaritaAyarlari
        let durum: HaritaDurumu
        let oyun: OyunDeposu
        weak var harita: MLNMapView?
        private var ilkAcilis = true

        // Yolculuk çizimi ve arabanın hareketi.
        private var stilHazir = false
        private var kareBaglantisi: CADisplayLink?
        private var cizilenAnahtar: String?? = .none
        private var cizilenGorsel: String?? = .none  // haritadaki arabanın görseli (kiralanan model ve renk)
        private var izleyiciler: [String: RotaIzleyici] = [:]
        private var sonKonum: CLLocationCoordinate2D?
        private var sonYon: Double = 0
        private var sonIlerleme: Double = -1
        /// Kamera arabayı takip ediyor mu (elle kaydırınca bırakır, "arabama dön" geri açar).
        private var takip = false

        private var abonelik: AnyCancellable?
        private var trafikAboneligi: AnyCancellable?
        private var otoyolAboneligi: AnyCancellable?
        /// Arabanın ilçesi en son nerede bakıldı (her karede değil, araba ~60 m kayınca bakılır).
        private var ilceBakilanKonum: CLLocationCoordinate2D?
        private let ilceBulucu = IlceBulucu()
        /// Şoförlü ve boştaki arabalar.
        private let filoCizici: FiloCizici

        @MainActor
        init(ayarlar: HaritaAyarlari, durum: HaritaDurumu, oyun: OyunDeposu) {
            self.ayarlar = ayarlar
            self.durum = durum
            self.oyun = oyun
            self.filoCizici = FiloCizici()
            super.init()
            abonelik = durum.$seviye.combineLatest(durum.$gizliTurler, durum.$arabaIlcesi)
                .receive(on: RunLoop.main)
                .sink { [weak self] _, _, _ in
                    MainActor.assumeIsolated { self?.yerleriGuncelle() }
                }
            otoyolAboneligi = durum.$otoyolAcik
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    MainActor.assumeIsolated { self?.otoyolGuncelle() }
                }
            trafikAboneligi = oyun.$trafik.combineLatest(durum.$trafikAcik)
                .receive(on: RunLoop.main)
                .sink { [weak self] _, _ in
                    MainActor.assumeIsolated { self?.trafikGuncelle() }
                }
        }

        private var cizilenTrafik: String?

        @MainActor
        func trafikGuncelle() {
            guard stilHazir, let style = harita?.style else { return }
            TrafikKatmani.goster(style, durum.trafikAcik)
            if durum.trafikAcik, oyun.trafik?.anahtar != cizilenTrafik {
                cizilenTrafik = oyun.trafik?.anahtar
                TrafikKatmani.guncelle(style, oyun.trafik)
            }
        }

        @MainActor
        func yerleriGuncelle() {
            guard stilHazir, let style = harita?.style else { return }
            OyunKatmanlari.yerleriGoster(style, ilceler: durum.gorunenIlceler, gizli: durum.gizliTurler)
            OyunKatmanlari.onemlileriGoster(style, acik: true,  // Türkiye yakınlığında zaten saydam
                                            ilceler: durum.gorunenIlceler, gizli: durum.gizliTurler)
        }

        @MainActor
        func otoyolGuncelle() {
            guard stilHazir, let style = harita?.style else { return }
            for ad in ["yol-otoyol-kenar", "yol-otoyol"] {
                style.layer(withIdentifier: ad)?.isVisible = durum.otoyolAcik
            }
        }

        /// Araba başka ilçeye geçtiyse oradaki yerler görünür olur.
        @MainActor
        private func arabaIlcesiniBak(_ konum: CLLocationCoordinate2D) {
            if let b = ilceBakilanKonum,
               abs(b.latitude - konum.latitude) < 0.0005, abs(b.longitude - konum.longitude) < 0.0007 { return }
            ilceBakilanKonum = konum
            let ilce = ilceBulucu.ilce(konum)
            if ilce != durum.arabaIlcesi { durum.arabaIlcesi = ilce }
        }

        deinit { kareBaglantisi?.invalidate() }

        func baslat() {
            let b = CADisplayLink(target: self, selector: #selector(kare))
            b.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            b.add(to: .main, forMode: .common)
            kareBaglantisi = b
        }

        @objc private func kare() {
            MainActor.assumeIsolated { kareCiz() }
        }

        /// Her karede: yolculuk değiştiyse yolu çiz, arabayı yerine koy, gerekirse kamerayı takip ettir.
        @MainActor
        private func kareCiz() {
            guard stilHazir, let harita, let style = harita.style, let d = oyun.durum else { return }
            let an = oyun.sunucuSimdi

            // Görsel sadece kiralama (model, renk) değişince yenilenir; her karede asset aranmaz.
            let gorselAnahtari = d.kiralama.map { "\($0.model.id)|\($0.renk ?? "")" }
            if cizilenGorsel != .some(gorselAnahtari) {
                cizilenGorsel = .some(gorselAnahtari)
                AracKatmani.gorselDegistir(
                    style, ad: d.kiralama.flatMap { AracGorseli.ad(modelId: $0.model.id, renk: $0.renk) },
                    yaya: d.kiralama == nil)
                sonKonum = nil  // simge değişti: yön (yayada 0) hemen uygulansın
            }

            let anahtar: String? = d.gidis.map { "g|\($0.baslangicAn.timeIntervalSince1970)" }
                ?? d.yolculuk.map { "\($0.id)|\($0.durum)" }
            if cizilenAnahtar != .some(anahtar) {
                cizilenAnahtar = .some(anahtar)
                if let g = d.gidis {
                    RotaKatmani.cizGidis(style, gidis: g)
                } else {
                    // Polis durdurunca yol ve varış gizlenir: yolcunun gideceği yer akılda olmalı.
                    RotaKatmani.ciz(style, yolculuk: d.yolculuk?.durduruldu == true ? nil : d.yolculuk)
                }
                sonIlerleme = -1
                yolculukDegisti(d)
            }

            var konum = d.arac.koordinat
            var yon = sonYon
            var hareketli = false
            if let g = d.gidis {
                let a = gidisIzleyici(g).an(oyun.gecenDakika(g.baslangicAn, an))
                konum = a.konum; yon = a.yon; hareketli = !a.bitti
                if abs(a.ilerleme - sonIlerleme) > 0.002 {
                    sonIlerleme = a.ilerleme
                    RotaKatmani.ilerleme(style, a.ilerleme)
                }
            } else if let y = d.yolculuk {
                switch y.durum {
                case "yolcuya_gidiliyor":
                    let a = izleyici(y, alisa: true).an(oyun.gecenDakika(y.kabulAn, an))
                    konum = a.konum; yon = a.yon; hareketli = !a.bitti
                case "goturuluyor", "yolcu_arabada":
                    let a = izleyici(y, alisa: false).an(oyun.gecenDakika(y.alisAn, an))
                    konum = a.konum; yon = a.yon; hareketli = !a.bitti
                    if abs(a.ilerleme - sonIlerleme) > 0.002 {
                        sonIlerleme = a.ilerleme
                        RotaKatmani.ilerleme(style, a.ilerleme)
                    }
                case "durduruldu":
                    // Araba çevirme noktasında durur.
                    if let n = y.cevirme?.durdurma { konum = n.koordinat }
                default:
                    break
                }
            }

            if sonKonum.map({ $0.latitude != konum.latitude || $0.longitude != konum.longitude }) ?? true
                || yon != sonYon {
                AracKatmani.guncelle(style, konum: konum, yon: yon)
                sonKonum = konum
                sonYon = yon
                arabaIlcesiniBak(konum)
            }
            if takip && hareketli {
                harita.setCenter(konum, animated: false)
            }

            filoCizici.ciz(style, filo: d.filoListesi, an: an, oyun: oyun, rotaAcik: durum.filoRotaAcik)
            CevirmeKatmani.guncelle(style, cevirmeler: d.cevirmeler ?? [], durdurma: d.yolculuk?.cevirme?.durdurma)
        }

        private func gidisIzleyici(_ g: Gidis) -> RotaIzleyici {
            let anahtar = "g|\(g.baslangicAn.timeIntervalSince1970)"
            if let i = izleyiciler[anahtar] { return i }
            let i = RotaIzleyici(g.rota)
            izleyiciler = [anahtar: i]
            return i
        }

        private func izleyici(_ y: Yolculuk, alisa: Bool) -> RotaIzleyici {
            // Rota değişebilir (dolaşma, polisin bekletmesi): anahtarda süre ve nokta sayısı da var.
            let rota = alisa ? y.alisaRota : y.yolculukRota
            let anahtar = "\(y.id)|\(alisa)|\(rota.sureDk)|\(rota.noktalar.count)"
            if let i = izleyiciler[anahtar] { return i }
            let i = RotaIzleyici(rota)
            izleyiciler = [anahtar: i]  // sadece güncel yolculuk tutulur
            return i
        }

        /// Yeni teklifte bütün yolu göster; yolculuk başlayınca arabayı takip et.
        @MainActor
        private func yolculukDegisti(_ d: OyunDurumu) {
            if let harita, d.gidis != nil {
                // Şubeye gidiş: yolculuktaki gibi araba takip edilir.
                if case .turkiye = durum.seviye { durum.seviye = .il("İstanbul") }
                takip = true
                harita.setCenter(sonKonum ?? d.arac.koordinat,
                                 zoomLevel: max(harita.zoomLevel, ayarlar.takipYakinligi), animated: true)
                return
            }
            guard let harita, let y = d.yolculuk else {
                takip = false
                return
            }
            if case .turkiye = durum.seviye { durum.seviye = .il("İstanbul") }
            switch y.durum {
            case "teklif":
                takip = false
                let tum = [d.arac.koordinat] + y.alisaRota.koordinatlar + y.yolculukRota.koordinatlar
                guard let ilk = tum.first else { return }
                var sw = ilk, ne = ilk
                for k in tum {
                    sw.latitude = min(sw.latitude, k.latitude); sw.longitude = min(sw.longitude, k.longitude)
                    ne.latitude = max(ne.latitude, k.latitude); ne.longitude = max(ne.longitude, k.longitude)
                }
                let ust = harita.safeAreaInsets.top + 90
                harita.setVisibleCoordinateBounds(
                    MLNCoordinateBounds(sw: sw, ne: ne),
                    edgePadding: UIEdgeInsets(top: ust, left: 40, bottom: 400, right: 40),
                    animated: true, completionHandler: nil)
            default:
                takip = true
                harita.setCenter(sonKonum ?? d.arac.koordinat,
                                 zoomLevel: max(harita.zoomLevel, ayarlar.takipYakinligi), animated: true)
            }
        }

        /// Elle kaydırma/yakınlaştırma kamerayı takipten çıkarır.
        func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {
            let elle: MLNCameraChangeReason = [.gesturePan, .gesturePinch, .gestureZoomIn, .gestureZoomOut,
                                                .gestureOneFingerZoom]
            if !reason.intersection(elle).isEmpty { takip = false }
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

        func filoyaGit(_ id: String) {
            MainActor.assumeIsolated {
                guard let harita, let konum = filoCizici.konumlar[id] else { return }
                takip = false
                harita.setCenter(konum, zoomLevel: max(harita.zoomLevel, ayarlar.aracYakinligi), animated: true)
                if case .turkiye = durum.seviye { durum.seviye = .il("İstanbul") }
            }
        }

        func arabayaGit() {
            guard let harita else { return }
            takip = true
            let konum = sonKonum ?? ayarlar.aracBaslangic
            harita.setCenter(konum, zoomLevel: max(harita.zoomLevel, ayarlar.aracYakinligi), animated: true)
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
            TrafikKatmani.ekle(style)
            AracKatmani.ekle(style, konum: ayarlar.aracBaslangic)
            RotaKatmani.ekle(style)
            stilHazir = true
            cizilenGorsel = .none
            MainActor.assumeIsolated {
                FiloCizici.ekle(style)
                CevirmeKatmani.ekle(style)
                filoCizici.stilYenilendi()
                yerleriGuncelle()
                trafikGuncelle()
                otoyolGuncelle()
            }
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
                let alan = CGRect(x: nokta.x - 14, y: nokta.y - 14, width: 28, height: 28)
                // Önce filodaki arabalar: kartı açılır.
                if let f = harita.visibleFeatures(in: alan, styleLayerIdentifiers: FiloCizici.dokunulanKatmanlar).first,
                   let id = f.attribute(forKey: "id") as? String {
                    durum.seciliYer = nil
                    durum.seciliFilo = id
                    return
                }
                durum.seciliFilo = nil
                // Sonra durağın haber verdiği çevirmeler.
                if let c = harita.visibleFeatures(in: alan, styleLayerIdentifiers: CevirmeKatmani.dokunulanKatmanlar).first,
                   let id = c.attribute(forKey: "id") as? String, id != "durdurma" {
                    durum.seciliYer = nil
                    durum.seciliCevirme = id
                    return
                }
                durum.seciliCevirme = nil
                // Sonra oyunun yerleri: dokunulan yere yakınlaş, altta ne olduğunu göster.
                let yerKatmanlari = Set(OyunKatmanlari.yerTurleri.flatMap { ["yer-\($0.tur)", "yer-onemli-\($0.tur)"] })
                if let yer = harita.visibleFeatures(in: alan, styleLayerIdentifiers: yerKatmanlari).first,
                   let tur = yer.attribute(forKey: "tur") as? String {
                    durum.seciliYer = SeciliYer(ad: (yer.attribute(forKey: "ad") as? String) ?? "", tur: tur,
                                                subeId: (yer.attribute(forKey: "sube_id") as? NSNumber)?.intValue)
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
        YerTuru(tur: "rentacar", ad: "Rent a Car", simge: "key.fill", renk: rentacarRengi),
    ]

    static let rentacarRengi = UIColor(red: 0.0, green: 0.62, blue: 0.62, alpha: 1)

    static func yerTuru(_ tur: String) -> YerTuru? { yerTurleri.first { $0.tur == tur } }


    static let yaziRengi = UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
    static let disRengi = UIColor(red: 0.925, green: 0.925, blue: 0.937, alpha: 1)

    /// Türkiye → il geçişi bu yakınlık aralığında yumuşakça olur.
    static let gecisBasi: Double = 6.0  // İstanbul seçilince harita ~7 yakınlığa iner; ilçeler hemen görünsün
    static let gecisSonu: Double = 6.6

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

        // 5) Oyunun yerleri: sadece seçili ilçede, oyuncunun açık bıraktığı türler görünür
        //    (yerleriGoster ile). Başta hiçbiri görünmez.
        for t in yerTurleri {
            style.setImage(simgeResmi(t.simge, renk: t.renk), forName: "yer-\(t.tur)")
            let katman = MLNSymbolStyleLayer(identifier: "yer-\(t.tur)", source: yerler)
            katman.predicate = NSPredicate(format: "tur == %@ AND ilce == %@", t.tur, yokIlce)
            katman.iconImageName = NSExpression(forConstantValue: "yer-\(t.tur)")
            katman.iconScale = yakinlikla([9: 0.55, 12: 0.8, 15: 1])
            katman.iconOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1])
            katman.iconAllowsOverlap = NSExpression(forConstantValue: true)
            katman.iconIgnoresPlacement = NSExpression(forConstantValue: true)
            style.addLayer(katman)

            // Simge yerler (havalimanı, büyük stadyum, şehir hastanesi, büyük AVM):
            // ilçe seçmeden İstanbul seviyesinde de, biraz büyük görünür.
            let onemli = MLNSymbolStyleLayer(identifier: "yer-onemli-\(t.tur)", source: yerler)
            onemli.predicate = NSPredicate(format: "tur == %@ AND ilce == %@", t.tur, yokIlce)
            onemli.iconImageName = NSExpression(forConstantValue: "yer-\(t.tur)")
            onemli.iconScale = yakinlikla([gecisBasi: 0.6, 9: 0.8, 12: 0.95, 15: 1.1])
            onemli.iconOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1])
            onemli.iconAllowsOverlap = NSExpression(forConstantValue: true)
            onemli.iconIgnoresPlacement = NSExpression(forConstantValue: true)
            style.addLayer(onemli)
        }

        let onemliAdi = MLNSymbolStyleLayer(identifier: "yer-onemli-adi", source: yerler)
        onemliAdi.text = NSExpression(forKeyPath: "ad")
        onemliAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Bold"])
        onemliAdi.textFontSize = yakinlikla([8.5: 9.5, 12: 11])
        onemliAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        onemliAdi.textHaloColor = NSExpression(forConstantValue: UIColor.white)
        onemliAdi.textHaloWidth = NSExpression(forConstantValue: 1.5)
        onemliAdi.textAnchor = NSExpression(forConstantValue: "top")
        onemliAdi.textOffset = NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: 1.2)))
        onemliAdi.maximumTextWidth = NSExpression(forConstantValue: 9)
        onemliAdi.textOptional = NSExpression(forConstantValue: true)
        onemliAdi.minimumZoomLevel = 8.5
        onemliAdi.predicate = NSPredicate(format: "ilce == %@", yokIlce)
        style.addLayer(onemliAdi)

        let ilceAdi = MLNSymbolStyleLayer(identifier: "ilce-adi", source: ilceAdlari)
        ilceAdi.text = NSExpression(forKeyPath: "ad")
        ilceAdi.textFontNames = NSExpression(forConstantValue: ["Noto Sans Bold"])
        ilceAdi.textFontSize = yakinlikla([gecisSonu: 11, 11: 15])
        ilceAdi.textColor = NSExpression(forConstantValue: yaziRengi)
        ilceAdi.textHaloColor = NSExpression(forConstantValue: UIColor.white.withAlphaComponent(0.85))
        ilceAdi.textHaloWidth = NSExpression(forConstantValue: 1.4)
        ilceAdi.textOpacity = yakinlikla([gecisBasi: 0, gecisSonu: 1, 12.5: 1, 13.5: 0])
        // Uzaktayken çakışan adlardan önceliği düşük olan gizlenir; yakınlaştıkça hepsi çıkar.
        // Öncelik ve sınırın ortasındaki nokta: Backend/araclar/etiket_ortala.py.
        ilceAdi.textAllowsOverlap = NSExpression(forConstantValue: false)
        ilceAdi.textPadding = NSExpression(forConstantValue: 6)
        ilceAdi.symbolSortKey = NSExpression(forKeyPath: "oncelik")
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
        yerAdi.minimumZoomLevel = 13.5
        yerAdi.predicate = NSPredicate(format: "ilce == %@", yokIlce)
        style.addLayer(yerAdi)

        return ilKutulari()
    }

    /// Hiçbir yerin ilçesi olmayan ad: yerleri gizlemek için.
    static let yokIlce = "-"

    /// Yerleri sadece verilen ilçelerde ve gizlenmemiş türlerde gösterir; ilçe yoksa hiçbirini.
    static func yerleriGoster(_ style: MLNStyle, ilceler: [String], gizli: Set<String>) {
        let liste = ilceler.isEmpty ? [yokIlce] : ilceler
        for t in yerTurleri {
            let gorunur = !gizli.contains(t.tur)
            (style.layer(withIdentifier: "yer-\(t.tur)") as? MLNSymbolStyleLayer)?.predicate =
                NSPredicate(format: "tur == %@ AND ilce IN %@", t.tur, gorunur ? liste : [yokIlce])
        }
        let acik = yerTurleri.map(\.tur).filter { !gizli.contains($0) }
        (style.layer(withIdentifier: "yer-adi") as? MLNSymbolStyleLayer)?.predicate =
            NSPredicate(format: "ilce IN %@ AND tur IN %@", liste, acik)
    }

    /// Simge yerler: Türkiye seviyesi dışında hep görünür (gizlenmemiş türlerde);
    /// görünen ilçelerdekiler zaten normal katmanda olduğu için orada tekrar çizilmez.
    static func onemlileriGoster(_ style: MLNStyle, acik gorunur: Bool, ilceler: [String], gizli: Set<String>) {
        let liste = ilceler.isEmpty ? [yokIlce] : ilceler
        for t in yerTurleri {
            let p = gorunur && !gizli.contains(t.tur)
                ? NSPredicate(format: "tur == %@ AND onemli == YES AND NOT (ilce IN %@)", t.tur, liste)
                : NSPredicate(format: "tur == %@ AND ilce == %@", t.tur, yokIlce)
            (style.layer(withIdentifier: "yer-onemli-\(t.tur)") as? MLNSymbolStyleLayer)?.predicate = p
        }
        let acik = yerTurleri.map(\.tur).filter { !gizli.contains($0) }
        (style.layer(withIdentifier: "yer-onemli-adi") as? MLNSymbolStyleLayer)?.predicate = gorunur
            ? NSPredicate(format: "onemli == YES AND NOT (ilce IN %@) AND tur IN %@", liste, acik)
            : NSPredicate(format: "ilce == %@", yokIlce)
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
