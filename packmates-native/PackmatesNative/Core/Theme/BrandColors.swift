import SwiftUI

/// Mirrors style.css's `:root` design tokens exactly — the single source
/// of truth for every brand color used outside the per-screen `.font()`
/// calls that already carry their own explicit colors.
enum Brand {
    static let navy = Color(hex: "113a58")
    static let navyDeep = Color(hex: "0d3347")
    static let navyMid = Color(hex: "1a5878")
    static let tealA = Color(hex: "0c7a7a")
    static let tealADark = Color(hex: "096464")
    static let green = Color(hex: "5f9d30")
    static let greenDark = Color(hex: "4d8225")
    static let green2 = Color(hex: "7cc63e")
    static let bg = Color(hex: "eef1f5")
    static let surface = Color.white
    static let textPrimary = Color(hex: "0a1f2e")
    static let textSecondary = Color(hex: "3d5a70")
    static let textTertiary = Color(hex: "7a9aad")
    static let border = Color(hex: "d8e5ee")
    /// AI-derived content (refine button, quantity reasons, the
    /// destination-items section). Purple rather than the app's green so a
    /// model-suggested number is always visually distinguishable from the
    /// deterministic engine's own output. Matches .pl-ai-btn /
    /// .packing-tag--ai in packing-list.css.
    static let aiAccent = Color(hex: "6b4bd6")
}
