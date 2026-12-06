import SwiftUI

/// Port of signup.html / login.html's `.socials` row — the "or continue
/// with" divider and the Google and Apple buttons.
///
/// UI ONLY for now, on purpose. The flows behind them aren't wired yet and
/// can't be until two things exist outside this repo:
///
///   Apple  — `com.apple.developer.applesignin` in the entitlements file
///            (it currently holds only `aps-environment`) and the
///            capability enabled on the App ID.
///   Google — either an iOS OAuth client ID (GoogleService-Info.plist has
///            BUNDLE_ID and PROJECT_ID but no CLIENT_ID — it's the Firebase
///            push config, not a sign-in client), or a redirect URL
///            allow-listed in Supabase so the system-browser flow
///            (ASWebAuthenticationSession + signInWithOAuth) can be used
///            with the existing web client.
///
/// `onTap` is deliberately a parameter rather than a no-op baked in here,
/// so wiring them up later is a change at the call site and this view
/// doesn't need to know anything about auth.
struct SocialSignInRow: View {
    enum Provider { case google, apple }

    var onTap: (Provider) -> Void = { _ in }
    @State private var language = LanguageManager.shared

    var body: some View {
        VStack(spacing: 16) {
            // `.divider`: a rule either side of the label.
            HStack(spacing: 12) {
                line
                Text(language.tr("login.orContinueWith"))
                    .font(.montserrat(.medium, size: 11.5))
                    .foregroundStyle(.white.opacity(0.2))
                    .fixedSize()
                line
            }

            HStack(spacing: 10) {
                button(.google, label: "Google") { GoogleGlyph() }
                button(.apple, label: "Apple") {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 15))
                        .foregroundStyle(.white)
                }
            }
        }
    }

    private var line: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(height: 1)
    }

    /// `.social-btn`: equal width, translucent fill, hairline border,
    /// icon and label centred with a 7pt gap.
    private func button<Icon: View>(
        _ provider: Provider, label: String, @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button { onTap(provider) } label: {
            HStack(spacing: 7) {
                icon().frame(width: 16, height: 16)
                Text(label)
                    .font(.montserrat(.semibold, size: 12.5))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.1), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Google's four-colour "G", traced from the same four `<path>`s the web
/// pages use (24×24 viewBox). Drawn rather than bundled as an image so it
/// stays crisp at any size and needs no asset.
private struct GoogleGlyph: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                // Blue is the official fill for the first path; the web
                // markup has #ea4335 there, which is a mistake in that SVG
                // (it makes the right-hand bar red instead of blue).
                shape(Self.blue).fill(Color(hex: "4285f4"))
                shape(Self.green).fill(Color(hex: "34a853"))
                shape(Self.yellow).fill(Color(hex: "fbbc05"))
                shape(Self.red).fill(Color(hex: "ea4335"))
            }
            .scaleEffect(s, anchor: .topLeading)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }

    private func shape(_ build: (inout Path) -> Void) -> Path {
        var p = Path(); build(&p); return p
    }

    // M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z
    private static let blue: (inout Path) -> Void = { p in
        p.move(to: .init(x: 22.56, y: 12.25))
        p.addCurve(to: .init(x: 22.36, y: 10), control1: .init(x: 22.56, y: 11.47), control2: .init(x: 22.49, y: 10.72))
        p.addLine(to: .init(x: 12, y: 10))
        p.addLine(to: .init(x: 12, y: 14.26))
        p.addLine(to: .init(x: 17.92, y: 14.26))
        p.addCurve(to: .init(x: 15.71, y: 17.57), control1: .init(x: 17.66, y: 15.63), control2: .init(x: 16.88, y: 16.79))
        p.addLine(to: .init(x: 15.71, y: 20.34))
        p.addLine(to: .init(x: 19.28, y: 20.34))
        p.addCurve(to: .init(x: 22.56, y: 12.25), control1: .init(x: 21.36, y: 18.42), control2: .init(x: 22.56, y: 15.6))
        p.closeSubpath()
    }

    // M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z
    private static let green: (inout Path) -> Void = { p in
        p.move(to: .init(x: 12, y: 23))
        p.addCurve(to: .init(x: 19.28, y: 20.34), control1: .init(x: 14.97, y: 23), control2: .init(x: 17.46, y: 22.02))
        p.addLine(to: .init(x: 15.71, y: 17.57))
        p.addCurve(to: .init(x: 12, y: 18.63), control1: .init(x: 14.73, y: 18.23), control2: .init(x: 13.48, y: 18.63))
        p.addCurve(to: .init(x: 5.84, y: 14.1), control1: .init(x: 9.14, y: 18.63), control2: .init(x: 6.71, y: 16.7))
        p.addLine(to: .init(x: 2.18, y: 14.1))
        p.addLine(to: .init(x: 2.18, y: 16.94))
        p.addCurve(to: .init(x: 12, y: 23), control1: .init(x: 3.99, y: 20.53), control2: .init(x: 7.7, y: 23))
        p.closeSubpath()
    }

    // M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l3.66-2.84z
    private static let yellow: (inout Path) -> Void = { p in
        p.move(to: .init(x: 5.84, y: 14.09))
        p.addCurve(to: .init(x: 5.49, y: 12), control1: .init(x: 5.62, y: 13.43), control2: .init(x: 5.49, y: 12.73))
        p.addCurve(to: .init(x: 5.84, y: 9.91), control1: .init(x: 5.49, y: 11.27), control2: .init(x: 5.62, y: 10.57))
        p.addLine(to: .init(x: 5.84, y: 7.07))
        p.addLine(to: .init(x: 2.18, y: 7.07))
        p.addCurve(to: .init(x: 1, y: 12), control1: .init(x: 1.43, y: 8.55), control2: .init(x: 1, y: 10.22))
        p.addCurve(to: .init(x: 2.18, y: 16.93), control1: .init(x: 1, y: 13.78), control2: .init(x: 1.43, y: 15.45))
        p.closeSubpath()
    }

    // M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z
    private static let red: (inout Path) -> Void = { p in
        p.move(to: .init(x: 12, y: 5.38))
        p.addCurve(to: .init(x: 16.21, y: 7.02), control1: .init(x: 13.62, y: 5.38), control2: .init(x: 15.06, y: 5.94))
        p.addLine(to: .init(x: 19.36, y: 3.87))
        p.addCurve(to: .init(x: 12, y: 1), control1: .init(x: 17.45, y: 2.09), control2: .init(x: 14.97, y: 1))
        p.addCurve(to: .init(x: 2.18, y: 7.07), control1: .init(x: 7.7, y: 1), control2: .init(x: 3.99, y: 3.47))
        p.addLine(to: .init(x: 5.84, y: 9.91))
        p.addCurve(to: .init(x: 12, y: 5.38), control1: .init(x: 6.71, y: 7.31), control2: .init(x: 9.14, y: 5.38))
        p.closeSubpath()
    }
}
