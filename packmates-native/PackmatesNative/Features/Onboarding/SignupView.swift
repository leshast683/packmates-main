import SwiftUI

@MainActor
@Observable
final class SignupViewModel {
    var name = ""
    var email = ""
    var password = ""
    var gender = ""
    var isLoading = false
    var errorMessage: String?
    var showCheckYourEmail = false

    private let authService = AuthService()

    static let genderOptions = [
        ("male", "Male"),
        ("female", "Female"),
        ("nonbinary", "Non-binary")
    ]

    func submit() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        let language = Locale.current.language.languageCode?.identifier

        switch await authService.register(name: name, email: email, password: password, gender: gender, language: language) {
        case .success:
            break // AppState's auth-state listener drives navigation from here.
        case .needsEmailConfirmation:
            showCheckYourEmail = true
        case .failure(let message):
            errorMessage = message
        }
    }
}

struct SignupView: View {
    @State private var viewModel = SignupViewModel()

    var body: some View {
        Group {
            if viewModel.showCheckYourEmail {
                checkYourEmailView
            } else {
                formView
            }
        }
        .navigationTitle("Create Account")
    }

    private var formView: some View {
        Form {
            Section {
                TextField("Name", text: $viewModel.name)
                    .textContentType(.name)
                TextField("Email", text: $viewModel.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                SecureField("Password", text: $viewModel.password)
                    .textContentType(.newPassword)
                Picker("Gender", selection: $viewModel.gender) {
                    Text("Select...").tag("")
                    ForEach(SignupViewModel.genderOptions, id: \.0) { value, label in
                        Text(label).tag(value)
                    }
                }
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
                        Text("Create Account")
                    }
                }
                .disabled(viewModel.isLoading || viewModel.name.isEmpty || viewModel.email.isEmpty || viewModel.password.isEmpty || viewModel.gender.isEmpty)
            }
        }
    }

    private var checkYourEmailView: some View {
        VStack(spacing: 16) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
            Text("Check your email")
                .font(.montserrat(.bold, size: 20))
            Text("We've sent a confirmation link to \(viewModel.email). Open it, then come back and log in.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    NavigationStack { SignupView() }
}
