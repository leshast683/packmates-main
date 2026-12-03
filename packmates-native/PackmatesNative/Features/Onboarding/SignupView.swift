import SwiftUI

@MainActor
@Observable
final class SignupViewModel {
    var name = ""
    var email = ""
    var password = ""
    var confirmPassword = ""
    var gender = ""
    var isLoading = false
    var errorMessage: String?
    var showCheckYourEmail = false

    private let authService = AuthService()

    static let genderOptions = [
        ("male", "Male"),
        ("female", "Female"),
        ("nonbinary", "Non-binary"),
    ]

    var isValid: Bool {
        !name.isEmpty && !email.isEmpty && password.count >= 8 && !gender.isEmpty && password == confirmPassword
    }

    func submit() async {
        errorMessage = nil
        guard password == confirmPassword else {
            errorMessage = "Passwords don't match."
            return
        }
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

/// Port of signup.html — same dark gradient/frosted-card chrome as
/// LoginView, with name/email/password/confirm-password fields and the
/// three gender pill buttons matching signup.html's .gender-btn group.
struct SignupView: View {
    @State private var viewModel = SignupViewModel()
    @FocusState private var focusedField: Field?
    @State private var showPassword = false

    private enum Field { case name, email, password, confirm }

    var body: some View {
        AuthBackground {
            if viewModel.showCheckYourEmail {
                checkYourEmailView
            } else {
                formView
            }
        }
    }

    private var formView: some View {
        VStack(spacing: 0) {
            AuthLogo()

            Text("Create Account").font(.blauerNue(.bold, size: 24)).foregroundStyle(.white)
            Text("Start packing smarter today")
                .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
                .padding(.bottom, 22)

            if let message = viewModel.errorMessage {
                AuthMessage(text: message).padding(.bottom, 14)
            }

            VStack(alignment: .leading, spacing: 6) {
                AuthFieldLabel(text: "Full Name")
                TextField("Your name", text: $viewModel.name)
                    .authFieldStyle()
                    .textContentType(.name)
                    .focused($focusedField, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .email }
            }
            .padding(.bottom, 14)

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
                            TextField("Min. 8 characters", text: $viewModel.password)
                        } else {
                            SecureField("Min. 8 characters", text: $viewModel.password)
                        }
                    }
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .confirm }
                    Button(showPassword ? "Hide" : "Show") { showPassword.toggle() }
                        .font(.montserrat(.semibold, size: 11)).foregroundStyle(.white.opacity(0.4))
                        .buttonStyle(.plain)
                }
                .authFieldStyle()
            }
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 6) {
                AuthFieldLabel(text: "Confirm Password")
                SecureField("Repeat password", text: $viewModel.confirmPassword)
                    .authFieldStyle()
                    .textContentType(.newPassword)
                    .focused($focusedField, equals: .confirm)
                    .submitLabel(.go)
                    .onSubmit { Task { await viewModel.submit() } }
            }
            .padding(.bottom, 16)

            VStack(alignment: .leading, spacing: 8) {
                AuthFieldLabel(text: "Gender")
                HStack(spacing: 8) {
                    ForEach(SignupViewModel.genderOptions, id: \.0) { value, label in
                        genderButton(value: value, label: label)
                    }
                }
            }
            .padding(.bottom, 22)

            AuthSubmitButton(title: "Create Account", isLoading: viewModel.isLoading, isDisabled: !viewModel.isValid) {
                Task { await viewModel.submit() }
            }
            .padding(.bottom, 20)

            HStack(spacing: 4) {
                Text("Already have an account?").font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
                NavigationLink("Sign in") { LoginView() }
                    .font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.green)
            }
        }
    }

    private func genderButton(value: String, label: String) -> some View {
        let selected = viewModel.gender == value
        return Button { viewModel.gender = value } label: {
            Text(label)
                .font(.montserrat(.semibold, size: 11.5))
                .foregroundStyle(selected ? .white : .white.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(selected ? Brand.green.opacity(0.25) : .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? Brand.green : .white.opacity(0.1), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    private var checkYourEmailView: some View {
        VStack(spacing: 14) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 40)).foregroundStyle(Brand.green)
            Text("Check your email").font(.blauerNue(.bold, size: 19)).foregroundStyle(.white)
            Text("We've sent a confirmation link to \(viewModel.email). Open it, then come back and log in.")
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
