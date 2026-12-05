import SwiftUI
import UIKit

/// Montserrat is the real website/app's body typeface (style.css: `body {
/// font-family: 'Montserrat', sans-serif }`) — bundled here so the native
/// app reads as the same product, not a generic system-font app.
extension Font {
    /// Only Regular/Medium/ExtraBold are bundled (same three files the web
    /// app ships), so `.semibold` maps to Medium — the nearest real weight
    /// above Regular. Without that case it fell through to Regular, which
    /// silently rendered every `.semibold` call site unweighted.
    static func montserrat(_ weight: Font.Weight = .regular, size: CGFloat) -> Font {
        switch weight {
        case .medium, .semibold: .custom("Montserrat-Medium", size: size)
        case .bold, .heavy, .black: .custom("Montserrat-ExtraBold", size: size)
        default: .custom("Montserrat-Regular", size: size)
        }
    }
}

extension UIFont {
    static func montserrat(_ weight: Font.Weight = .regular, size: CGFloat) -> UIFont {
        switch weight {
        case .medium, .semibold: UIFont(name: "Montserrat-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium)
        case .bold, .heavy, .black: UIFont(name: "Montserrat-ExtraBold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
        default: UIFont(name: "Montserrat-Regular", size: size) ?? .systemFont(ofSize: size)
        }
    }
}

/// Blauer Nue is the web app's secondary display face — used only for a
/// handful of large headline-style numbers/titles (dash stats, trip-card
/// titles, the hero destination name, the big packing-progress percentage),
/// never for body text.
extension Font {
    static func blauerNue(_ weight: Font.Weight = .heavy, size: CGFloat) -> Font {
        switch weight {
        case .medium: .custom("BlauerNue-Medium", size: size)
        case .light, .thin, .ultraLight: .custom("BlauerNue-Light", size: size)
        default: .custom("BlauerNue-Heavy", size: size)
        }
    }
}
