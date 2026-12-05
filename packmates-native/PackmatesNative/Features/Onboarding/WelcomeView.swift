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
            ZStack {
                // Same gradient as Login/Signup's AuthBackground - a bare
                // system-white screen here is exactly the kind of flash
                // this app works hard to avoid everywhere else (splash,
                // launch screen), since this is what a logged-out launch
                // lands on right after the splash.
                LinearGradient(
                    colors: [Color(hex: "082233"), Brand.navyDeep, Brand.navy],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                VStack(spacing: 28) {
                    Spacer()

                    VStack(spacing: 10) {
                        Image("LaunchIcon")
                            .resizable().scaledToFit()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                        Text("Packmates")
                            .font(.blauerNue(.heavy, size: 30)).foregroundStyle(.white)
                        Text("Pack smarter, together.")
                            .font(.montserrat(size: 13)).foregroundStyle(.white.opacity(0.55))
                    }

                    Spacer()

                    VStack(spacing: 12) {
                        NavigationLink {
                            LoginView()
                        } label: {
                            Text(language.tr("login.signIn"))
                                .font(.montserrat(.bold, size: 14)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(Brand.green, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            SignupView()
                        } label: {
                            Text(language.tr("signup.createAccountBtn"))
                                .font(.montserrat(.bold, size: 14)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 14)
                                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.18), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 40)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

#Preview {
    WelcomeView()
}
