import SwiftUI

/// Shared chrome for login.html/signup.html's matching design: a dark
/// navy gradient background behind a centered frosted-glass card with
/// the app logo. Used by LoginView/SignupView/ResetPasswordView so the
/// three auth screens don't each reimplement the identical background.
struct AuthBackground<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "082233"), Brand.navyDeep, Brand.navy],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    content
                        .padding(28)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24))
                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.1), lineWidth: 1))
                        .shadow(color: .black.opacity(0.4), radius: 40, y: 20)
                        .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
            }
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
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.1), lineWidth: 1))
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
            .foregroundStyle(.white.opacity(0.5))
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
            .background(isDisabled ? Brand.green.opacity(0.5) : Brand.green, in: RoundedRectangle(cornerRadius: 12))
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
