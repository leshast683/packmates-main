import SwiftUI

/// The bottom nav's Packing glyph: a rounded backpack body with a looped
/// top handle, a lid flap that tapers to a point, and a U-shaped front
/// pocket.
///
/// Drawn as one stroked `Path` rather than stacked SwiftUI primitives.
/// The earlier version composed a RoundedRectangle, a small rounded rect
/// and a half-circle, which could suggest a backpack but had no lid flap
/// and no open-bottomed pocket — the two details that actually make the
/// shape read as one. Those need real path geometry, and stroking a
/// single path also keeps every line the same weight, which stacking
/// separate shapes did not.
///
/// Coordinates are fractions of the frame, taken off the reference
/// artwork, so the glyph keeps its proportions at any size. The art is
/// slightly taller than wide, so it's laid out inside a centred box of
/// the frame's smaller dimension rather than stretched to fill.
struct BackpackIcon: View {
    /// Matches the reference's stroke weight relative to the glyph width.
    private let strokeFraction: CGFloat = 0.072

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            BackpackShape()
                .stroke(style: StrokeStyle(
                    lineWidth: side * strokeFraction,
                    lineCap: .round,
                    lineJoin: .round
                ))
                .frame(width: side * 0.86, height: side)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

private struct BackpackShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + w * x, y: rect.minY + h * y)
        }
        var path = Path()

        // ── Top handle: a loop rising out of the body's shoulders ──
        path.move(to: p(0.34, 0.175))
        path.addCurve(to: p(0.66, 0.175),
                      control1: p(0.34, 0.015),
                      control2: p(0.66, 0.015))

        // ── Body: square-ish shoulders, generously rounded base ──
        let topR: CGFloat = 0.20, botR: CGFloat = 0.22
        path.move(to: p(0.0, 0.42))
        path.addCurve(to: p(0.0 + topR, 0.175),
                      control1: p(0.0, 0.27),
                      control2: p(0.06, 0.175))
        path.addLine(to: p(1.0 - topR, 0.175))
        path.addCurve(to: p(1.0, 0.42),
                      control1: p(0.94, 0.175),
                      control2: p(1.0, 0.27))
        path.addLine(to: p(1.0, 1.0 - botR))
        path.addCurve(to: p(1.0 - botR, 1.0),
                      control1: p(1.0, 1.0 - botR * 0.3),
                      control2: p(1.0 - botR * 0.3, 1.0))
        path.addLine(to: p(0.0 + botR, 1.0))
        path.addCurve(to: p(0.0, 1.0 - botR),
                      control1: p(0.0 + botR * 0.3, 1.0),
                      control2: p(0.0, 1.0 - botR * 0.3))
        path.closeSubpath()

        // ── Lid flap: straight sides down, then angled into a blunt point ──
        path.move(to: p(0.27, 0.175))
        path.addLine(to: p(0.27, 0.46))
        path.addLine(to: p(0.38, 0.565))
        path.addLine(to: p(0.62, 0.565))
        path.addLine(to: p(0.73, 0.46))
        path.addLine(to: p(0.73, 0.175))

        // ── Front pocket: rounded top, open at the bottom ──
        let pr: CGFloat = 0.13
        path.move(to: p(0.22, 0.90))
        path.addLine(to: p(0.22, 0.70 + pr))
        path.addCurve(to: p(0.22 + pr, 0.70),
                      control1: p(0.22, 0.70 + pr * 0.3),
                      control2: p(0.22 + pr * 0.3, 0.70))
        path.addLine(to: p(0.78 - pr, 0.70))
        path.addCurve(to: p(0.78, 0.70 + pr),
                      control1: p(0.78 - pr * 0.3, 0.70),
                      control2: p(0.78, 0.70 + pr * 0.3))
        path.addLine(to: p(0.78, 0.90))

        return path
    }
}

#Preview {
    HStack(spacing: 24) {
        BackpackIcon().frame(width: 22, height: 22)
        BackpackIcon().frame(width: 44, height: 44)
        BackpackIcon().frame(width: 120, height: 120)
    }
    .foregroundStyle(Color(red: 0.13, green: 0.20, blue: 0.29))
    .padding()
}
