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

struct LoginView: View {
    @State private var viewModel = LoginViewModel()

    var body: some View {
        Form {
            Section {
                TextField("Email", text: $viewModel.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                SecureField("Password", text: $viewModel.password)
                    .textContentType(.password)
            }

            if viewModel.showEmailNotConfirmed {
                Section {
                    Text("Please confirm your email before logging in — check your inbox for the confirmation link.")
                        .foregroundStyle(.orange)
                }
            } else if let message = viewModel.errorMessage {
                Section {
                    Text(message).foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task { await viewModel.submit() }
                } label: {
                    if viewModel.isLoading {
                        ProgressView()
                    } else {
                        Text("Log In")
                    }
                }
                .disabled(viewModel.isLoading || viewModel.email.isEmpty || viewModel.password.isEmpty)
            }

            Section {
                NavigationLink("Forgot password?") {
                    ResetPasswordView()
                }
            }
        }
        .navigationTitle("Log In")
    }
}

#Preview {
    NavigationStack { LoginView() }
}
