import SwiftUI

/// Market uygulaması: şimdilik boş mağaza (ürünler sonra gelecek).
struct MarketUygulamasi: View {
    let k: CGFloat
    @State private var goster = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14 * k) {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.15, green: 0.75, blue: 0.38).opacity(0.18))
                        .frame(width: 120 * k, height: 120 * k)
                        .scaleEffect(goster ? 1 : 0.6)
                    Image(systemName: "cart.fill")
                        .font(.system(size: 48 * k, weight: .semibold))
                        .foregroundStyle(Color(red: 0.30, green: 0.85, blue: 0.45))
                        .symbolEffect(.bounce, value: goster)
                }
                Text("Ürün yok")
                    .font(.system(size: 17 * k, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .opacity(goster ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .navigationTitle("Market")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.black, for: .navigationBar)
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.65)) { goster = true }
        }
    }
}
