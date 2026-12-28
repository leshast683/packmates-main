import SwiftUI

@MainActor
@Observable
final class LoginViewModel {
    var email = ""
    var password = ""
    var isLoading = false
    var errorMessage: String?
    var showEmailNotConfirmed = false

    private let authService = AuthService()
    private let appleSignIn = AppleSignInService()

    func submit() async {
        errorMessage = nil
        showEmailNotConfirmed = false
        isLoading = true
        defer { isLoading = false }

        switch await authService.login(email: email, password: password) {
        case .success, .needsEmailConfirmation:
            break // AppState's auth-state listener drives navigation from here.
        case .failure(let message):
            if message == "EMAIL_NOT_CONFIRMED" {
                showEmailNotConfirmed = true
            } else {
                errorMessage = message
            }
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

/// Port of login.html — dark gradient background, frosted card, "Welcome
/// Back" heading, email/password fields, Remember Me/Forgot Password
/// row, green submit button. Social sign-in buttons aren't ported -
/// Apple/Google ID-token sign-in needs external provider setup this
/// project hasn't done yet (same deferral as the original native-rewrite
/// plan), so showing those buttons here would just be dead UI.
struct LoginView: View {
    @State private var viewModel = LoginViewModel()
    @FocusState private var focusedField: Field?
    @State private var showPassword = false
    @State private var language = LanguageManager.shared

    private enum Field { case email, password }

    var body: some View {
        AuthBackground(map: .navy) {
            VStack(spacing: 0) {
                AuthLogo()

                Text(language.tr("login.welcomeBack")).font(.blauerNue(.bold, size: 24)).foregroundStyle(.white)
                Text(language.tr("login.subtitle"))
                    .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.58))
                    .padding(.bottom, 22)

                if viewModel.showEmailNotConfirmed {
                    AuthMessage(text: language.tr("login.confirmEmailFirst"))
                        .padding(.bottom, 14)
                } else if let message = viewModel.errorMessage {
                    AuthMessage(text: message).padding(.bottom, 14)
                }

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
                                TextField(language.tr("login.passwordPlaceholder"), text: $viewModel.password)
                            } else {
                                SecureField(language.tr("login.passwordPlaceholder"), text: $viewModel.password)
                            }
                        }
                        .textContentType(.password)
                        .focused($focusedField, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { Task { await viewModel.submit() } }
                        Button(showPassword ? language.tr("login.hide") : language.tr("login.show")) { showPassword.toggle() }
                            .font(.montserrat(.semibold, size: 11)).foregroundStyle(.white.opacity(0.58))
                            .buttonStyle(.plain)
                    }
                    .authFieldStyle()
                }
                .padding(.bottom, 16)

                HStack {
                    Spacer()
                    NavigationLink(language.tr("login.forgotPassword")) {
                        ResetPasswordView()
                    }
                    .font(.montserrat(.bold, size: 11.5)).foregroundStyle(Brand.green)
                }
                .padding(.bottom, 20)

                AuthSubmitButton(
                    title: language.tr("login.signIn"), isLoading: viewModel.isLoading,
                    isDisabled: viewModel.email.isEmpty || viewModel.password.isEmpty
                ) {
                    Task { await viewModel.submit() }
                }
                .padding(.bottom, 20)

                SocialSignInRow { provider in
                    Task { await viewModel.signIn(with: provider) }
                }

                    .padding(.bottom, 20)


                HStack(spacing: 4) {
                    Text(language.tr("login.noAccount")).font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.58))
                    NavigationLink(language.tr("login.signUp")) { SignupView() }
                        .font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.green)
                }
            }
        }
    }
}

#Preview {
    NavigationStack { LoginView() }
}
