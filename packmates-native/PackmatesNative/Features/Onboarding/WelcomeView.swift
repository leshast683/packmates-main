import SwiftUI

struct WelcomeView: View {
    // Proof-of-concept for Phase 5's i18n mechanism: these two labels come
    // from the real TRANSLATIONS keys via LanguageManager, so switching
    // language in Profile re-renders them with no reload. Full rewiring of
    // every other screen's strings is a deliberately separate follow-up
    // (see the Phase 5 commit notes) — this screen demonstrates the
    // mechanism works end-to-end, not a full UI pass.
    @State private var language = LanguageManager.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()

                VStack(spacing: 8) {
                    Text("Packmates")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("Pack smarter, together.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(spacing: 12) {
                    NavigationLink(language.tr("login.signIn")) {
                        LoginView()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    NavigationLink(language.tr("signup.createAccountBtn")) {
                        SignupView()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
            }
        }
    }
}

#Preview {
    WelcomeView()
}
