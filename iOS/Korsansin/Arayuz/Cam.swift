import SwiftUI

// iOS 27 cam dili: yeni sistemde Liquid Glass (.glassEffect), eskisinde buzlu cam.
// Cam zemin dokunmayı kendisi yakalamaz: contentShape olmadan tuşun boş yerine
// (yazının dışına) basınca dokunma alttaki haritaya geçiyordu. Bütün cam yüzeyler
// artık şekillerinin tamamıyla dokunma alır; kartın boş yerine basmak da haritaya gitmez.

extension View {
    /// Yüzen cam yüzey.
    @ViewBuilder
    func cam<S: Shape>(_ sekil: S, etkilesimli: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(etkilesimli ? .regular.interactive() : .regular, in: sekil)
                .contentShape(sekil)
        } else {
            self.background(.ultraThinMaterial, in: sekil)
                .overlay(sekil.stroke(.white.opacity(0.55), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 14, y: 5)
                .contentShape(sekil)
        }
    }

    /// Renkli cam (ana tuşlar).
    @ViewBuilder
    func renkliCam<S: Shape>(_ sekil: S, renk: Color) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(renk).interactive(), in: sekil)
                .contentShape(sekil)
        } else {
            self.background(renk.gradient, in: sekil)
                .overlay(sekil.stroke(.white.opacity(0.35), lineWidth: 0.5))
                .shadow(color: renk.opacity(0.35), radius: 12, y: 5)
                .contentShape(sekil)
        }
    }
}

/// Basınca hafifçe küçülen tuş davranışı.
struct BasmaStili: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

enum Renkler {
    static let ana = Color(red: 1.0, green: 0.76, blue: 0.03)  // korsan sarısı
    static let anaUI = UIColor(red: 1.0, green: 0.76, blue: 0.03, alpha: 1)
    static let para = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let alis = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let varis = Color(red: 1.0, green: 0.27, blue: 0.23)
}
