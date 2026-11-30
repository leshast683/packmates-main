import SwiftUI
import UIKit

/// Montserrat is the real website/app's body typeface (style.css: `body {
/// font-family: 'Montserrat', sans-serif }`) — bundled here so the native
/// app reads as the same product, not a generic system-font app.
extension Font {
    static func montserrat(_ weight: Font.Weight = .regular, size: CGFloat) -> Font {
        switch weight {
        case .medium: .custom("Montserrat-Medium", size: size)
        case .bold, .heavy, .black: .custom("Montserrat-ExtraBold", size: size)
        default: .custom("Montserrat-Regular", size: size)
        }
    }
}

extension UIFont {
    static func montserrat(_ weight: Font.Weight = .regular, size: CGFloat) -> UIFont {
        switch weight {
        case .medium: UIFont(name: "Montserrat-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium)
        case .bold, .heavy, .black: UIFont(name: "Montserrat-ExtraBold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
        default: UIFont(name: "Montserrat-Regular", size: size) ?? .systemFont(ofSize: size)
        }
    }
}
