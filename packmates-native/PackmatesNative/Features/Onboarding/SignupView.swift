import SwiftUI

@MainActor
@Observable
final class SignupViewModel {
    var name = ""
    var email = ""
    var password = ""
    var confirmPassword = ""
    var gender = ""
    /* signup.html lets you pick the account's language on the form itself,
       defaulting to whatever getLang() resolves. Previously this screen
       read Locale.current at submit time, so a language chosen anywhere in
       the app was ignored and the account was created in the device's
       language regardless. */
    var language = LanguageManager.shared.currentLanguage
    var isLoading = false
    var errorMessage: String?
    var showCheckYourEmail = false
    var didRegisterSuccessfully = false

    private let authService = AuthService()
    private let appleSignIn = AppleSignInService()

    static let genderOptions = [
        ("male", "signup.genderMale"),
        ("female", "signup.genderFemale"),
        ("nonbinary", "signup.genderNonbinary"),
    ]

    static let languageOptions = [
        ("en", "English"), ("es", "Español (LatAm)"), ("uk", "Українська"),
        ("pt", "Português (Brasil)"), ("de", "Deutsch"), ("fr", "Français"), ("ja", "日本語"),
    ]

    /* Web's only hard minimum is 6 (Auth.register), even though the
       placeholder reads "Min. 8 characters". Kept at 8 here so the field
       can't claim one rule and accept another. */
    var isValid: Bool {
        !name.isEmpty && !email.isEmpty && password.count >= 8 && !gender.isEmpty && password == confirmPassword
    }

    /// Port of signup.html's checkStrength() — display only, never blocks
    /// submit. Score is how many of: 8+ chars, an uppercase, a digit, a
    /// symbol.
    var passwordStrength: Int {
        guard !password.isEmpty else { return 0 }
        var score = 0
        if password.count >= 8 { score += 1 }
        if password.rangeOfCharacter(from: .uppercaseLetters) != nil { score += 1 }
        if password.rangeOfCharacter(from: .decimalDigits) != nil { score += 1 }
        if password.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil { score += 1 }
        return score
    }

    func submit() async {
        errorMessage = nil
        guard password == confirmPassword else {
            errorMessage = LanguageManager.shared.tr("signup.passwordMismatch")
            return
        }
        isLoading = true
        defer { isLoading = false }

        switch await authService.register(name: name, email: email, password: password, gender: gender, language: language) {
        case .success:
            // AppState's auth-state listener drives navigation from here;
            // this flag only tells RootView's LoggedInGate to show the
            // Welcome Tour once, for this specific signup.
            didRegisterSuccessfully = true
        case .needsEmailConfirmation:
            showCheckYourEmail = true
        case .failure(let message):
            errorMessage = message
        }
    }

    /// Shared by both onboarding screens. The sheet is Apple's, so there
    /// is no "loading" to show until it closes; backing out of it returns
    /// an empty message, which stays empty rather than putting "something
    /// went wrong" under a button the person deliberately dismissed.
    @MainActor
    func signIn(with provider: SocialSignInRow.Provider) async {
        errorMessage = nil
        let outcome = switch provider {
        case .apple:  await authService.signInWithApple(using: appleSignIn)
        case .google: await authService.signInWithGoogle()
        }
        if case .failure(let message) = outcome, !message.isEmpty {
            errorMessage = message
        }
        // Success needs nothing here: AppState's auth-state listener
        // drives navigation, same as a password login.
    }

}

/// Port of signup.html — same dark gradient/frosted-card chrome as
/// LoginView, with name/email/password/confirm-password fields and the
/// three gender pill buttons matching signup.html's .gender-btn group.
struct SignupView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = SignupViewModel()
    @FocusState private var focusedField: Field?
    @State private var showPassword = false
    @State private var language = LanguageManager.shared

    private enum Field { case name, email, password, confirm }

    var body: some View {
        AuthBackground {
            if viewModel.showCheckYourEmail {
                checkYourEmailView
            } else {
                formView
            }
        }
        .onChange(of: viewModel.didRegisterSuccessfully) {
            if viewModel.didRegisterSuccessfully { appState.justSignedUp = true }
        }
    }

    private var formView: some View {
        VStack(spacing: 0) {
            AuthLogo()

            Text(language.tr("signup.title")).font(.blauerNue(.bold, size: 24)).foregroundStyle(.white)
            Text(language.tr("signup.subtitle"))
                .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.58))
                .padding(.bottom, 22)

            if let message = viewModel.errorMessage {
                AuthMessage(text: message).padding(.bottom, 14)
            }

            VStack(alignment: .leading, spacing: 6) {
                AuthFieldLabel(text: language.tr("signup.fullName"))
                TextField(language.tr("signup.namePlaceholder"), text: $viewModel.name)
                    .authFieldStyle()
                    .textContentType(.name)
                    .focused($focusedField, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .email }
            }
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 6) {
                AuthFieldLabel(text: language.tr("login.email"))
                TextField(language.tr("login.emailPlaceholder"), text: $viewModel.email)
                    .authFieldStyle()
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($focusedField, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
            }
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 6) {
                AuthFieldLabel(text: language.tr("login.password"))
                HStack {
                    Group {
                        if showPassword {
                            TextField(language.tr("signup.passwordPlaceholderMin"), text: $viewModel.password)
                        } else {
                            SecureField(language.tr("signup.passwordPlaceholderMin"), text: $viewModel.password)
                        }
                    }
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .confirm }
                    Button(showPassword ? language.tr("login.hide") : language.tr("login.show")) { showPassword.toggle() }
                        .font(.montserrat(.semibold, size: 11)).foregroundStyle(.white.opacity(0.58))
                        .buttonStyle(.plain)
                }
                .authFieldStyle()
            }
            /* Four bars + a word, straight under the password field.
               Display only — it never blocks submit, exactly as on web. */
            PasswordStrengthBar(score: viewModel.passwordStrength)
                .padding(.top, 8).padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 6) {
                AuthFieldLabel(text: language.tr("signup.confirmPassword"))
                SecureField(language.tr("signup.repeatPasswordPlaceholder"), text: $viewModel.confirmPassword)
                    .authFieldStyle()
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .confirm)
                    .submitLabel(.go)
                    .onSubmit { Task { await viewModel.submit() } }
            }
            .padding(.bottom, 16)

            /* signup.html puts Language immediately before Gender. It
               switches the UI in place rather than calling setLang(),
               which would show the full-screen badge splash and reload —
               wiping everything already typed into the form. */
            VStack(alignment: .leading, spacing: 8) {
                AuthFieldLabel(text: language.tr("signup.language"))
                Menu {
                    ForEach(SignupViewModel.languageOptions, id: \.0) { code, label in
                        Button(label) {
                            viewModel.language = code
                            // Assigns through, so every tr() on this screen
                            // refreshes — but deliberately NOT
                            // selectLanguage(), which triggers the splash.
                            LanguageManager.shared.currentLanguage = code
                        }
                    }
                } label: {
                    HStack {
                        Text(SignupViewModel.languageOptions.first { $0.0 == viewModel.language }?.1
                             ?? viewModel.language)
                            .font(.montserrat(size: 14.4)).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 13)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.1), lineWidth: 1))
                }
            }
            .padding(.bottom, 16)

            VStack(alignment: .leading, spacing: 8) {
                AuthFieldLabel(text: language.tr("signup.gender"))
                HStack(spacing: 10) {
                    ForEach(SignupViewModel.genderOptions, id: \.0) { value, labelKey in
                        genderButton(value: value, label: language.tr(labelKey))
                    }
                }
            }
            .padding(.bottom, 22)

            AuthSubmitButton(title: language.tr("signup.createAccountBtn"), isLoading: viewModel.isLoading, isDisabled: !viewModel.isValid) {
                Task { await viewModel.submit() }
            }
            .padding(.bottom, 20)

            SocialSignInRow { provider in
                Task { await viewModel.signIn(with: provider) }
            }
                .padding(.bottom, 20)

            HStack(spacing: 4) {
                Text(language.tr("signup.alreadyHaveAccount")).font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.58))
                NavigationLink(language.tr("signup.signInLink")) { LoginView() }
                    .font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.green)
            }
        }
    }

    /// Port of signup.html's `.gender-btn` — a vertical card with the
    /// Mars/Venus/combined glyph above the label, not a text-only pill.
    private func genderButton(value: String, label: String) -> some View {
        let selected = viewModel.gender == value
        return Button { viewModel.gender = value } label: {
            VStack(spacing: 10) {
                GenderGlyph(kind: value)
                    .stroke(selected ? Color(hex: "7dcc40") : .white.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                    .frame(width: 30, height: 30)
                Text(label)
                    .font(.montserrat(.bold, size: 10.7))
                    .tracking(0.43)
                    .foregroundStyle(selected ? .white : .white.opacity(0.45))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18).padding(.bottom, 14).padding(.horizontal, 8)
            .background(selected ? Brand.green.opacity(0.16) : .white.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? Brand.green.opacity(0.7) : .white.opacity(0.12), lineWidth: 1)
            )
            // `.active`'s `box-shadow: 0 0 0 3px rgba(95,157,48,0.14)`.
            .overlay(
                RoundedRectangle(cornerRadius: 15.5)
                    .stroke(Brand.green.opacity(selected ? 0.14 : 0), lineWidth: 3)
                    .padding(-1.5)
            )
            .animation(.easeOut(duration: 0.18), value: selected)
        }
        .buttonStyle(.plain)
    }

    private var checkYourEmailView: some View {
        VStack(spacing: 14) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 40)).foregroundStyle(Brand.green)
            Text(language.tr("signup.checkYourEmailTitle")).font(.blauerNue(.bold, size: 19)).foregroundStyle(.white)
            Text("\(language.tr("signup.confirmationSentTo")) \(viewModel.email). \(language.tr("signup.clickLinkToActivate"))")
                .font(.montserrat(size: 12.5))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.vertical, 20)
    }
}

#Preview {
    NavigationStack { SignupView() }
}

/// The three gender glyphs from signup.html, traced from its inline SVGs
/// rather than approximated with SF Symbols — they're stroke-only line
/// drawings in a 24×24 viewBox, and no system symbol matches the
/// non-binary one (a circle carrying both the Venus cross and the Mars
/// arrow) at all.
///
/// Geometry is verbatim from signup.html:388-410. Note the Mars arrows
/// reach y=0 / y=1, i.e. they touch the very top of the box — which is why
/// the glyph is drawn into a square frame and not padded.
private struct GenderGlyph: Shape {
    /// "male" / "female" / "nonbinary" — the same values stored on the
    /// account, so this switches on them directly.
    let kind: String

    func path(in rect: CGRect) -> Path {
        // Everything below is in the SVG's own 24×24 space, then scaled.
        let s = min(rect.width, rect.height) / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * s, y: rect.minY + y * s)
        }
        func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: rect.minX + (cx - r) * s, y: rect.minY + (cy - r) * s,
                                   width: r * 2 * s, height: r * 2 * s))
        }
        func line(_ p: Path, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
            var p = p
            p.move(to: pt(x1, y1)); p.addLine(to: pt(x2, y2))
            return p
        }

        var path = Path()
        switch kind {
        case "male":
            path.addPath(circle(10, 10, 6))
            path = line(path, 14.2, 5.8, 20, 0)
            path.move(to: pt(16, 0)); path.addLine(to: pt(20, 0)); path.addLine(to: pt(20, 4))
        case "female":
            path.addPath(circle(12, 8, 6))
            path = line(path, 12, 14, 12, 22)
            path = line(path, 8, 19, 16, 19)
        default:   // nonbinary — both marks on one circle
            path.addPath(circle(12, 10, 6))
            path = line(path, 12, 16, 12, 22)
            path = line(path, 8.5, 19, 15.5, 19)
            path = line(path, 15.8, 5.2, 20, 1)
            path.move(to: pt(17, 1)); path.addLine(to: pt(20, 1)); path.addLine(to: pt(20, 4))
        }
        return path
    }
}

/// Port of signup.html's `.strength` bars + `.strength-hint`. The hint
/// keeps its height when empty (`min-height:16px` on web) so the form
/// doesn't jump the moment you start typing.
private struct PasswordStrengthBar: View {
    let score: Int
    @State private var language = LanguageManager.shared

    private static let colors = ["e74c3c", "e67e22", "f1c40f", "5f9d30"]
    private static let labelKeys = [
        "signup.strength.weak", "signup.strength.fair",
        "signup.strength.good", "signup.strength.strong",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(i < score ? Color(hex: Self.colors[score - 1]) : .white.opacity(0.1))
                        .frame(height: 3)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: score)

            Text(score > 0 ? language.tr(Self.labelKeys[score - 1]) : " ")
                .font(.montserrat(size: 10.4))
                .foregroundStyle(.white.opacity(0.35))
                .frame(height: 16, alignment: .leading)
        }
    }
}
