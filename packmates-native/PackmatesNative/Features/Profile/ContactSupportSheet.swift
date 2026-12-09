import SwiftUI
import UIKit

/// Port of profile.html's #contact-support-modal / submitContactSupport().
@MainActor
@Observable
final class ContactSupportViewModel {
    var name = ""
    var email = ""
    var message = ""
    var isSending = false
    var errorMessage: String?
    var didSend = false

    private let service = ContactSupportService()

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !email.trimmingCharacters(in: .whitespaces).isEmpty
            && !message.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func prefill(name: String?, email: String?) {
        if self.name.isEmpty { self.name = name ?? "" }
        if self.email.isEmpty { self.email = email ?? "" }
    }

    func submit() async {
        guard isValid else {
            errorMessage = "profile.support.missingFields"
            return
        }
        errorMessage = nil
        isSending = true
        defer { isSending = false }

        if let error = await service.send(name: name, email: email, message: message) {
            errorMessage = error
        } else {
            didSend = true
        }
    }
}

/// Floating centered card over a dimmed backdrop - matches web's
/// .modal-overlay/.modal.cs-modal (a centered dialog, not a bottom sheet).
struct ContactSupportSheet: View {
    let onDismiss: () -> Void
    @State private var viewModel = ContactSupportViewModel()
    let prefillName: String?
    let prefillEmail: String?
    @State private var language = LanguageManager.shared
    @FocusState private var focusedField: Field?

    private enum Field { case name, email, message }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            ScrollView(showsIndicators: false) {
                card
                    .padding(.horizontal, 24)
                    .padding(.vertical, 60)
                    .frame(maxWidth: .infinity, minHeight: UIScreen.main.bounds.height - 80)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { viewModel.prefill(name: prefillName, email: prefillEmail) }
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold)).foregroundStyle(Brand.textSecondary)
                .frame(width: 32, height: 32)
                .background(.white, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }

    private var card: some View {
        VStack(spacing: 0) {
            if viewModel.didSend {
                confirmation
            } else {
                form
            }
        }
        .background {
            if let uiImage = Self.bundledImage("contact_support_bg") {
                ZStack {
                    Image(uiImage: uiImage).resizable().scaledToFill()
                    Color.white.opacity(0.35)
                }
            } else {
                Brand.surface
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.3), radius: 36, y: 14)
        .overlay(alignment: .topTrailing) {
            closeButton.padding(14)
        }
    }

    private var form: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Group {
                    if let uiImage = Self.bundledImage("contact_support_icon") {
                        Image(uiImage: uiImage).resizable().scaledToFit()
                    } else {
                        ZStack {
                            Circle().fill(
                                LinearGradient(colors: [Color(hex: "f5a95f"), Brand.tealA], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            Image(systemName: "headphones")
                                .font(.system(size: 24, weight: .semibold)).foregroundStyle(.white)
                        }
                    }
                }
                .frame(width: 72, height: 72)

                Text(language.tr("profile.support.modalTitle")).font(.blauerNue(.heavy, size: 19)).foregroundStyle(Brand.textPrimary)

                Text(language.tr("profile.support.modalDesc"))
                    .font(.montserrat(size: 12.5))
                    .foregroundStyle(Brand.textSecondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 10) {
                iconField(icon: "person.fill") {
                    fieldText(language.tr("profile.support.nameLabel"))
                    TextField(language.tr("profile.support.namePlaceholder"), text: $viewModel.name)
                        .textContentType(.name)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .email }
                        .font(.montserrat(size: 13)).foregroundStyle(Brand.textPrimary)
                }
                iconField(icon: "envelope.fill") {
                    fieldText(language.tr("profile.support.emailLabel"))
                    TextField(language.tr("profile.support.emailPlaceholder"), text: $viewModel.email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($focusedField, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .message }
                        .font(.montserrat(size: 13)).foregroundStyle(Brand.textPrimary)
                }
                iconField(icon: "bubble.left.fill", alignTop: true) {
                    fieldText(language.tr("profile.support.messageLabel"))
                    TextEditor(text: $viewModel.message)
                        .focused($focusedField, equals: .message)
                        .frame(height: 70)
                        .scrollContentBackground(.hidden)
                        .font(.montserrat(size: 13)).foregroundStyle(Brand.textPrimary)
                        .overlay(alignment: .topLeading) {
                            if viewModel.message.isEmpty {
                                Text(language.tr("profile.support.messagePlaceholder"))
                                    .font(.montserrat(size: 13)).foregroundStyle(Brand.textTertiary)
                                    .padding(.top, 8).padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                }
            }

            if let error = viewModel.errorMessage {
                Text(language.tr(error)).font(.montserrat(size: 11.5)).foregroundStyle(.red)
            }

            HStack(spacing: 10) {
                Button {
                    onDismiss()
                } label: {
                    Text(language.tr("profile.support.cancel")).font(.montserrat(.bold, size: 13.5)).foregroundStyle(Brand.textSecondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Brand.bg, in: Capsule())
                        .overlay(Capsule().stroke(Brand.border, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.submit() }
                } label: {
                    Group {
                        if viewModel.isSending {
                            ProgressView().tint(.white)
                        } else {
                            HStack(spacing: 7) {
                                Image(systemName: "paperplane.fill").font(.system(size: 12))
                                Text(language.tr("profile.support.send")).font(.montserrat(.bold, size: 13.5))
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(
                        viewModel.isValid
                            ? AnyShapeStyle(LinearGradient(colors: [Brand.green, Brand.tealA], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Brand.border),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.isValid || viewModel.isSending)
            }
        }
        .padding(24)
    }

    private func fieldText(_ text: String) -> some View {
        Text(text).font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.textPrimary)
    }

    @ViewBuilder
    private func iconField(icon: String, alignTop: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: alignTop ? .top : .center, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15)).foregroundStyle(Brand.green)
                .frame(width: 22)
                .padding(.top, alignTop ? 3 : 0)
            VStack(alignment: .leading, spacing: 2) {
                content()
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(Brand.bg, in: RoundedRectangle(cornerRadius: 14))
    }

    private var confirmation: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44)).foregroundStyle(Brand.green)
            Text(language.tr("profile.support.sentTitle")).font(.blauerNue(.bold, size: 19)).foregroundStyle(Brand.textPrimary)
            Text(language.tr("profile.support.sentBody"))
                .font(.montserrat(size: 12.5))
                .multilineTextAlignment(.center)
                .foregroundStyle(Brand.textSecondary)

            Button {
                onDismiss()
            } label: {
                Text(language.tr("profile.support.done")).font(.montserrat(.bold, size: 13)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(
                        LinearGradient(colors: [Brand.green, Brand.tealA], startPoint: .leading, endPoint: .trailing),
                        in: Capsule()
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(28)
    }

    private static var imageCache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        for ext in ["png", "jpg"] {
            if let url = Bundle.main.url(forResource: name, withExtension: ext),
               let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                imageCache[name] = image
                return image
            }
        }
        return nil
    }
}

#Preview {
    ContactSupportSheet(onDismiss: {}, prefillName: "Alex", prefillEmail: "alex@example.com")
}
