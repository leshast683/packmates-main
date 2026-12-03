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

    private enum Field { case email, password }

    var body: some View {
        AuthBackground {
            VStack(spacing: 0) {
                AuthLogo()

                Text("Welcome Back").font(.blauerNue(.bold, size: 24)).foregroundStyle(.white)
                Text("Sign in to continue your adventure")
                    .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
                    .padding(.bottom, 22)

                if viewModel.showEmailNotConfirmed {
                    AuthMessage(text: "Please confirm your email before logging in — check your inbox for the confirmation link.")
                        .padding(.bottom, 14)
                } else if let message = viewModel.errorMessage {
                    AuthMessage(text: message).padding(.bottom, 14)
                }

                VStack(alignment: .leading, spacing: 6) {
                    AuthFieldLabel(text: "Email")
                    TextField("you@example.com", text: $viewModel.email)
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
                    AuthFieldLabel(text: "Password")
                    HStack {
                        Group {
                            if showPassword {
                                TextField("Enter your password", text: $viewModel.password)
                            } else {
                                SecureField("Enter your password", text: $viewModel.password)
                            }
                        }
                        .textContentType(.password)
                        .focused($focusedField, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { Task { await viewModel.submit() } }
                        Button(showPassword ? "Hide" : "Show") { showPassword.toggle() }
                            .font(.montserrat(.semibold, size: 11)).foregroundStyle(.white.opacity(0.4))
                            .buttonStyle(.plain)
                    }
                    .authFieldStyle()
                }
                .padding(.bottom, 16)

                HStack {
                    Spacer()
                    NavigationLink("Forgot password?") {
                        ResetPasswordView()
                    }
                    .font(.montserrat(.bold, size: 11.5)).foregroundStyle(Brand.green)
                }
                .padding(.bottom, 20)

                AuthSubmitButton(
                    title: "Sign In", isLoading: viewModel.isLoading,
                    isDisabled: viewModel.email.isEmpty || viewModel.password.isEmpty
                ) {
                    Task { await viewModel.submit() }
                }
                .padding(.bottom, 20)

                HStack(spacing: 4) {
                    Text("Don't have an account?").font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
                    NavigationLink("Sign up") { SignupView() }
                        .font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.green)
                }
            }
        }
    }
}

#Preview {
    NavigationStack { LoginView() }
}
