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

struct ResetPasswordView: View {
    @State private var viewModel = ResetPasswordViewModel()

    var body: some View {
        Group {
            if viewModel.didSend {
                VStack(spacing: 16) {
                    Image(systemName: "envelope.badge")
                        .font(.system(size: 48))
                        .foregroundStyle(Color.accentColor)
                    Text("Check your email")
                        .font(.montserrat(.bold, size: 20))
                    Text("If an account exists for \(viewModel.email), a reset link is on its way.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .padding()
            } else {
                Form {
                    Section {
                        TextField("Email", text: $viewModel.email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }

                    if let message = viewModel.errorMessage {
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
                                Text("Send Reset Link")
                            }
                        }
                        .disabled(viewModel.isLoading || viewModel.email.isEmpty)
                    }
                }
            }
        }
        .navigationTitle("Reset Password")
    }
}

#Preview {
    NavigationStack { ResetPasswordView() }
}
