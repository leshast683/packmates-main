import SwiftUI

/// Approximates lib/capacitor-nav.js's custom backpack SVG (a rounded
/// body + looped top handle + front pocket flap) using SwiftUI
/// primitives rather than hand-translating the exact bezier path data —
/// visually equivalent at the small size this renders at, and avoids the
/// built-in "backpack" SF Symbol, which rendered oddly at this size.
struct BackpackIcon: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.22)
                    .stroke(lineWidth: h * 0.075)
                    .frame(width: w * 0.76, height: h * 0.68)
                    .position(x: w * 0.5, y: h * 0.64)

                UnevenRoundedRectangle(topLeadingRadius: w * 0.05, bottomLeadingRadius: w * 0.28, bottomTrailingRadius: w * 0.28, topTrailingRadius: w * 0.05)
                    .stroke(lineWidth: h * 0.07)
                    .frame(width: w * 0.4, height: h * 0.24)
                    .position(x: w * 0.5, y: h * 0.4)

                Circle()
                    .trim(from: 0, to: 0.5)
                    .stroke(lineWidth: h * 0.075)
                    .frame(width: w * 0.26, height: w * 0.26)
                    .rotationEffect(.degrees(180))
                    .position(x: w * 0.5, y: h * 0.17)
            }
        }
    }
}
