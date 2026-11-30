import SwiftUI

/// Port of packing-list.css's `.pl-progress-wrap`/`-track`/`-fill`/`-pct` —
/// a green gradient bar, not the system's default-tinted `ProgressView`
/// (which would pick up the app's teal AccentColor instead of the real
/// per-screen green this page always uses).
struct PackingProgressBar: View {
    let packed: Int
    let total: Int

    private var pct: Int {
        guard total > 0 else { return 0 }
        return min(100, Int((Double(packed) / Double(total) * 100).rounded()))
    }

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 99)
                .fill(Brand.bg)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 99)
                            .fill(LinearGradient(colors: [Brand.green, Brand.green2], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * CGFloat(pct) / 100)
                    }
                }
            Text("\(pct)%")
                .font(.montserrat(.bold, size: 13))
                .foregroundStyle(Brand.green)
                .fixedSize()
        }
    }
}
