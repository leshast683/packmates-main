import SwiftUI
import UIKit

/// Shared chrome for login.html/signup.html's matching design: a dark
/// navy gradient background behind a centered frosted-glass card with
/// the app logo. Used by LoginView/SignupView/ResetPasswordView so the
/// three auth screens don't each reimplement the identical background.
struct AuthBackground<Content: View>: View {
    /// Which world-map artwork sits behind the card. Signup keeps
    /// signup.html's teal map; Sign In uses the navy one.
    enum Map {
        case teal, navy

        var asset: String { self == .teal ? "world_map_bg" : "world_map_bg_navy" }
        /// Shown through the map's transparent edges and before it decodes.
        var base: Color { self == .teal ? Color(hex: "2ab5b5") : Color(hex: "011942") }
        /// The navy artwork is already dark, so it needs far less scrim than
        /// the teal one to keep the frosted card readable.
        var scrim: Double { self == .teal ? 0.28 : 0.12 }
        /// signup.html's `.card` is rgba(4,30,30,0.62) — a green-black that
        /// sits naturally on the teal map but reads distinctly green over
        /// the navy one, so that variant gets a navy-black instead.
        var card: Color { self == .teal ? Color(hex: "041e1e") : Color(hex: "0d2a52") }
        /// How opaque that tint is. The teal map is high-contrast, so its
        /// card has to stay fairly solid or the coastline swallows the
        /// labels; the navy map is much flatter and reads better with the
        /// card lighter and more of the map showing through.
        var cardOpacity: Double { self == .teal ? 0.72 : 0.52 }
    }

    var map: Map = .teal
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 0) {
                    content
                        .padding(.horizontal, 28)
                        .padding(.top, 22)
                        .padding(.bottom, 28)
                        /* signup.html's `.card`: rgba(4,30,30,0.62) with a
                           0.13 white hairline. White-at-6% was fine over a
                           navy gradient, but over the world map it left the
                           labels and placeholders swimming in coastline. */
                        .background(map.card.opacity(map.cardOpacity), in: RoundedRectangle(cornerRadius: 24))
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.18), lineWidth: 1))
                        .shadow(color: .black.opacity(0.55), radius: 40, y: 20)
                        .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity)
                /* 60 top and bottom pushed the card well down the screen —
                   signup is the tallest of the three auth forms and was
                   already scrolling, so the headroom cost a visible chunk
                   of it. signup.html's own mobile rule is
                   `padding-top: calc(24px + safe-area-top)` with the body
                   top-aligned, which this now matches. */
                .padding(.top, 0)
                .padding(.bottom, 40)
            }
        }
        /* As a `.background`, not a ZStack sibling: an aspect-fill image
           sized to its own content made the stack enormous, which pushed
           the card clean off the screen (a blank teal page). A background
           can never grow its primary view. */
        .background {
            /* signup.html/login.html's real background: teal #2ab5b5 with
               img/world-map-bg.png covering it and a flat rgba(0,0,0,0.28)
               scrim to keep the frosted card legible. The port used a navy
               gradient, a straight divergence from the pages it mirrors. */
            map.base
                .overlay {
                    if let image = UIImage(named: map.asset) {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)  // background-size: cover
                    }
                }
                .overlay(Color.black.opacity(map.scrim))
                .clipped()
                .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

/// Port of login.html's `.logo` row.
struct AuthLogo: View {
    var body: some View {
        HStack(spacing: 10) {
            Image("LaunchIcon")
                .resizable().scaledToFit()
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 7))
            Text("PACKMATES AI")
                .font(.blauerNue(.bold, size: 13)).tracking(1.5)
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 28)
    }
}

/// Port of login.html's `.field input` style — translucent dark field on
/// the gradient background, not a system TextField's default chrome.
struct AuthFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.montserrat(size: 14))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 13)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.18), lineWidth: 1))
    }
}

extension View {
    func authFieldStyle() -> some View { modifier(AuthFieldStyle()) }
}

/// Port of standalone.css's `.field-label`: 0.68rem, weight 700,
/// 0.1em tracking, UPPERCASE, `rgba(255,255,255,0.5)`. The previous
/// version was semibold 11.5 at 0.75 opacity with no tracking and no
/// uppercasing, which read noticeably heavier and softer than the web
/// form it's meant to match.
struct AuthFieldLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.montserrat(.bold, size: 10.9))
            .tracking(1.1)
            .foregroundStyle(.white.opacity(0.68))
    }
}

/// Port of login.html's `.btn-submit`.
struct AuthSubmitButton: View {
    let title: String
    let isLoading: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isLoading {
                    ProgressView().tint(.white)
                } else {
                    Text(title).font(.montserrat(.bold, size: 13.5))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(isDisabled ? Brand.green.opacity(0.68) : Brand.green, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isLoading)
    }
}

/// Port of login.html's `.msg` error/info banner.
struct AuthMessage: View {
    let text: String
    var isError: Bool = true
    var body: some View {
        Text(text)
            .font(.montserrat(size: 12))
            .foregroundStyle(isError ? Color(hex: "ff8a80") : Color(hex: "7cc63e"))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background((isError ? Color.red : Brand.green).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
