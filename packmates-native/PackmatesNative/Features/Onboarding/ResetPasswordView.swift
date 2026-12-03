import SwiftUI

@MainActor
@Observable
final class ResetPasswordViewModel {
    var email = ""
    var isLoading = false
    var errorMessage: String?
    var didSend = false

    private let authService = AuthService()

    func submit() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            try await authService.sendPasswordReset(email: email)
            didSend = true
        } catch {
            errorMessage = "Couldn't send the reset email. Please check the address and try again."
        }
    }
}

/// Same dark gradient/frosted-card chrome as LoginView/SignupView,
/// matching login.html's own in-page reset panel (#resetForm).
struct ResetPasswordView: View {
    @State private var viewModel = ResetPasswordViewModel()

    var body: some View {
        AuthBackground {
            if viewModel.didSend {
                VStack(spacing: 14) {
                    Image(systemName: "envelope.badge")
                        .font(.system(size: 40)).foregroundStyle(Brand.green)
                    Text("Check your email").font(.blauerNue(.bold, size: 19)).foregroundStyle(.white)
                    Text("If an account exists for \(viewModel.email), a reset link is on its way.")
                        .font(.montserrat(size: 12.5))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    AuthLogo()

                    Text("Reset Password").font(.blauerNue(.bold, size: 22)).foregroundStyle(.white)
                    Text("We'll email you a link to get back in")
                        .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
                        .padding(.bottom, 22)

                    if let message = viewModel.errorMessage {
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
                    }
                    .padding(.bottom, 20)

                    AuthSubmitButton(title: "Send Reset Link", isLoading: viewModel.isLoading, isDisabled: viewModel.email.isEmpty) {
                        Task { await viewModel.submit() }
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack { ResetPasswordView() }
}
