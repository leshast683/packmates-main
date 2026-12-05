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
    var didRegisterSuccessfully = false

    private let authService = AuthService()

    static let genderOptions = [
        ("male", "signup.genderMale"),
        ("female", "signup.genderFemale"),
        ("nonbinary", "signup.genderNonbinary"),
    ]

    var isValid: Bool {
        !name.isEmpty && !email.isEmpty && password.count >= 8 && !gender.isEmpty && password == confirmPassword
    }

    func submit() async {
        errorMessage = nil
        guard password == confirmPassword else {
            errorMessage = LanguageManager.shared.tr("signup.passwordMismatch")
            return
        }
        isLoading = true
        defer { isLoading = false }

        let language = Locale.current.language.languageCode?.identifier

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
                .font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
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
                        .font(.montserrat(.semibold, size: 11)).foregroundStyle(.white.opacity(0.4))
                        .buttonStyle(.plain)
                }
                .authFieldStyle()
            }
            .padding(.bottom, 14)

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

            VStack(alignment: .leading, spacing: 8) {
                AuthFieldLabel(text: language.tr("signup.gender"))
                HStack(spacing: 8) {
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

            HStack(spacing: 4) {
                Text(language.tr("signup.alreadyHaveAccount")).font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.4))
                NavigationLink(language.tr("signup.signInLink")) { LoginView() }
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
