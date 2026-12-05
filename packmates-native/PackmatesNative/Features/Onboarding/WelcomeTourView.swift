import SwiftUI
import UIKit

/// Port of welcomeTour.html — a 5-slide swipeable tour shown once after
/// signup (gated on profile.tourSeen, same as web's pm_tour_seen flag).
/// Slide order/copy keys match the web page exactly even though its own
/// i18n key namespacing is non-sequential (s1→slide1, s4→slide2, s3→
/// slide3, s2→slide4, s5→slide5) — not a mistake here, just following it.
@MainActor
@Observable
final class WelcomeTourViewModel {
    var firstName = "Traveler"
    var profile = Profile()
    var selectedActivities: Set<PackingCategory> = []
    private(set) var userId: UUID?

    private let profileRepository = ProfileRepository()

    func load() async {
        guard let session = try? await supabase.auth.session else { return }
        userId = session.user.id
        if let loaded = try? await profileRepository.fetch(userId: session.user.id) {
            profile = loaded
            firstName = Self.firstName(from: loaded.name)
        }
    }

    /// Fire-and-forget, matching web's _finishTour() - never blocks
    /// navigation on the save succeeding.
    func finish() {
        guard let userId else { return }
        profile.tourSeen = true
        profile.favoriteActivities = Array(selectedActivities).map(\.rawValue)
        let snapshot = profile
        Task { try? await profileRepository.save(userId: userId, profile: snapshot) }
    }

    private static func firstName(from fullName: String?) -> String {
        guard let raw = fullName?.split(separator: " ").first, !raw.isEmpty else { return "Traveler" }
        return raw.prefix(1).uppercased() + raw.dropFirst().lowercased()
    }
}

struct WelcomeTourView: View {
    let onCreateTrip: () -> Void
    let onExplore: () -> Void

    @State private var viewModel = WelcomeTourViewModel()
    @State private var slide = 0
    @State private var language = LanguageManager.shared

    var body: some View {
        ZStack {
            TabView(selection: $slide) {
                slide1.tag(0)
                slide2.tag(1)
                slide3.tag(2)
                slide4.tag(3)
                slide5.tag(4)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            VStack {
                Spacer()
                progressDots
                    .padding(.bottom, 26)
            }
        }
        .background(Brand.navyDeep)
        .task { await viewModel.load() }
    }

    // MARK: Slide 1 — welcome

    private var slide1: some View {
        ZStack {
            slideBackground("welcome_tour_1")
            topScrim

            VStack(spacing: 0) {
                VStack(spacing: 14) {
                    Image("LaunchIcon")
                        .resizable().scaledToFit()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .shadow(radius: 10)
                    VStack(spacing: 4) {
                        Text(language.tr("onboarding.s1.titleLine1")).font(.blauerNue(.heavy, size: 24)).foregroundStyle(.white)
                        Text(language.tr("onboarding.s1.titleLine2", ["name": viewModel.firstName]))
                            .font(.blauerNue(.heavy, size: 24)).foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                    }
                    .tourTextShadow()
                    OutlinedText(
                        language.tr("onboarding.s1.subtitle"),
                        font: .montserrat(.semibold, size: 13.5), foreground: .white, maxWidth: 300
                    )
                }
                .padding(.top, 60)
                Spacer()
            }

            VStack {
                Spacer()
                Button {
                    withAnimation { slide = 1 }
                } label: {
                    Text(language.tr("onboarding.s1.cta"))
                        .font(.montserrat(.bold, size: 14))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(
                            LinearGradient(colors: [Brand.green, Brand.tealA], startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 72)
            }
        }
    }

    // MARK: Slide 2 — packing that adapts

    private var slide2: some View {
        ZStack {
            slideBackground("welcome_tour_2")
            topScrim
            VStack(spacing: 0) {
                slideHeader(
                    line1: language.tr("onboarding.s4.titleLine1"), line2: language.tr("onboarding.s4.titleLine2"),
                    subtitle: language.tr("onboarding.s4.subtitle")
                )
                Spacer()
            }
        }
    }

    // MARK: Slide 3 — pack together

    private var slide3: some View {
        ZStack {
            slideBackground("welcome_tour_3")
            topScrim
            VStack(spacing: 0) {
                slideHeader(
                    line1: language.tr("onboarding.s3.titleLine1"), line2: language.tr("onboarding.s3.titleLine2"),
                    subtitle: language.tr("onboarding.s3.subtitle")
                )
                Spacer()
            }
        }
    }

    // MARK: Slide 4 — activities grid

    private var slide4: some View {
        ZStack {
            slideBackground("welcome_tour_4")
            topScrim
            VStack(spacing: 14) {
                slideHeader(
                    line1: language.tr("onboarding.s2.titleLine1"), line2: language.tr("onboarding.s2.titleLine2"),
                    subtitle: language.tr("onboarding.s2.subtitle")
                )
                activityGrid
                Spacer()
            }
        }
    }

    private var activityGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(NewTripViewModel.activityChipCategories, id: \.self) { category in
                activityCard(category)
            }
        }
        .padding(.horizontal, 20)
    }

    private func activityCard(_ category: PackingCategory) -> some View {
        let isSelected = viewModel.selectedActivities.contains(category)
        return Button {
            if isSelected { viewModel.selectedActivities.remove(category) }
            else { viewModel.selectedActivities.insert(category) }
        } label: {
            VStack(spacing: 3) {
                if let uiImage = Self.bundledImage(Self.activityIconName(category)) {
                    Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 34, height: 34)
                }
                Text(Self.activityLabel(category).uppercased())
                    .font(.montserrat(.bold, size: 8)).tracking(0.2)
                    .foregroundStyle(isSelected ? Brand.greenDark : Brand.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .background(isSelected ? Brand.green.opacity(0.14) : .white.opacity(0.92), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? Brand.green : .clear, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }

    private static func activityIconName(_ category: PackingCategory) -> String {
        switch category {
        case .beach: "activity_beach"
        case .hiking: "activity_hiking"
        case .camping: "activity_camping"
        case .swimming: "activity_swimming"
        case .snowSports: "activity_snowsports"
        case .gym: "activity_gym"
        case .businessTrip: "activity_business"
        case .nightOut: "activity_nightout"
        case .baby: "activity_baby"
        case .themePark: "activity_themepark"
        case .festival: "activity_festival"
        case .roadTrip: "activity_roadtrip"
        case .citySightseeing: "activity_sightseeing"
        case .dining: "activity_dining"
        case .cruise: "activity_cruise"
        default: "activity_beach"
        }
    }

    private static func activityLabel(_ category: PackingCategory) -> String {
        switch category {
        case .businessTrip: "Business"
        case .citySightseeing: "Sightseeing"
        default: category.rawValue
        }
    }

    // MARK: Slide 5 — all set

    private var slide5: some View {
        ZStack {
            slideBackground("welcome_tour_5")
            whiteFog

            VStack {
                Spacer()
                VStack(spacing: 18) {
                    VStack(spacing: 6) {
                        Text(language.tr("onboarding.s5.title", ["name": viewModel.firstName]))
                            .font(.blauerNue(.heavy, size: 21)).foregroundStyle(Brand.textPrimary)
                            .multilineTextAlignment(.center)
                        Text(language.tr("onboarding.s5.subtitle"))
                            .font(.montserrat(size: 13)).foregroundStyle(Brand.textSecondary)
                    }

                    Button {
                        viewModel.finish()
                        onCreateTrip()
                    } label: {
                        HStack(spacing: 8) {
                            Text("+").font(.montserrat(.bold, size: 15))
                            Text(language.tr("onboarding.s5.ctaPrimary")).font(.montserrat(.bold, size: 14))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(
                            LinearGradient(colors: [Brand.green, Brand.tealA], startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    }
                    .buttonStyle(.plain)

                    Button {
                        viewModel.finish()
                        onExplore()
                    } label: {
                        Text(language.tr("onboarding.s5.ctaSecondary"))
                            .font(.montserrat(.semibold, size: 13))
                            .foregroundStyle(Brand.tealA)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 64)
            }
        }
    }

    // MARK: Shared pieces

    private func slideHeader(line1: String, line2: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text(line1).font(.blauerNue(.heavy, size: 22)).foregroundStyle(.white)
                Text(line2).font(.blauerNue(.heavy, size: 22)).foregroundStyle(.white)
            }
            .multilineTextAlignment(.center)
            .tourTextShadow()
            OutlinedText(subtitle, font: .montserrat(.semibold, size: 12.5), foreground: .white, maxWidth: 320)
        }
        .padding(.top, 60)
        .padding(.horizontal, 24)
    }

    private var topScrim: some View {
        LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
            .frame(maxWidth: .infinity, maxHeight: 320, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
    }

    private var bottomScrim: some View {
        LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
            .frame(maxWidth: .infinity, maxHeight: 340, alignment: .bottom)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
    }

    /// Simple version of the dark bottomScrim - fades the photo straight
    /// into solid white rather than a darkened/legible-over-photo treatment,
    /// so the slide's text sits on a plain white panel (dark text) instead
    /// of over the image itself.
    private var whiteFog: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: 0.58),
                .init(color: .white.opacity(0.55), location: 0.74),
                .init(color: .white.opacity(0.75), location: 0.88),
                .init(color: .white.opacity(0.82), location: 1.0),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var progressDots: some View {
        HStack(spacing: 5) {
            ForEach(0..<5, id: \.self) { i in
                if i > 0 {
                    Rectangle()
                        .fill(i <= slide ? Brand.green : Brand.textTertiary.opacity(0.4))
                        .frame(width: 22, height: 2)
                }
                Circle()
                    .fill(i <= slide ? Brand.green : Color.white)
                    .frame(width: i == slide ? 16 : 9, height: i == slide ? 16 : 9)
                    .overlay(Circle().stroke(i <= slide ? .clear : Brand.textTertiary.opacity(0.45), lineWidth: 1))
                    .overlay(i == slide ? Circle().stroke(.white, lineWidth: 2.5) : nil)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            }
        }
        .animation(.easeOut(duration: 0.25), value: slide)
    }

    private func slideBackground(_ name: String) -> some View {
        GeometryReader { geo in
            Group {
                if let uiImage = Self.bundledImage(name) {
                    Image(uiImage: uiImage).resizable().scaledToFill()
                } else {
                    Brand.navyDeep
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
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

/// Small subtitle text over a busy photo needs a hard black outline, not
/// just a soft shadow, to stay readable - SwiftUI has no native text
/// stroke, so this fakes one by stacking 8 black copies of the same text
/// offset in a ring behind the real (colored) copy.
private struct OutlinedText: View {
    let text: String
    let font: Font
    let foreground: Color
    var maxWidth: CGFloat?

    init(_ text: String, font: Font, foreground: Color, maxWidth: CGFloat? = nil) {
        self.text = text
        self.font = font
        self.foreground = foreground
        self.maxWidth = maxWidth
    }

    private let strokeWidth: CGFloat = 0.6

    private var offsets: [CGSize] {
        [-strokeWidth, 0, strokeWidth].flatMap { dx in
            [-strokeWidth, 0, strokeWidth].compactMap { dy -> CGSize? in
                (dx == 0 && dy == 0) ? nil : CGSize(width: dx, height: dy)
            }
        }
    }

    var body: some View {
        ZStack {
            ForEach(offsets.indices, id: \.self) { i in
                textView.foregroundStyle(.black).offset(offsets[i])
            }
            textView.foregroundStyle(foreground)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                .shadow(color: .white.opacity(0.85), radius: 2.5)
                .shadow(color: .white.opacity(0.55), radius: 5.5)
                .shadow(color: .white.opacity(0.3), radius: 9)
        }
    }

    private var textView: some View {
        Text(text)
            .font(font)
            .multilineTextAlignment(.center)
            .frame(maxWidth: maxWidth)
    }
}

/// Drop shadow behind white title/subtitle text over busy photo
/// backgrounds - matches web's wt-title-scrim/wt-subtitle-scrim intent
/// (keeping text legible against the photo) with a dark shadow instead of
/// a glow, since this native version uses white text rather than web's
/// dark text-on-light-photo treatment.
private extension View {
    func tourTextShadow() -> some View {
        self
            .shadow(color: .black.opacity(0.55), radius: 7, y: 2)
            .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
    }
}

#Preview {
    WelcomeTourView(onCreateTrip: {}, onExplore: {})
}
