import SwiftUI
import UIKit

/// Notices the moment someone's packing tier actually advances.
///
/// Port of lib/badge-levels.js's `checkBadgeLevelUp()`, including the part
/// that matters most: the **first** call for a given account never
/// celebrates. Otherwise signing in on a new device would throw a
/// "Congratulations" for a tier the person reached months ago — that is
/// discovering history, not an achievement happening now.
///
/// Stored per user, so one person's tier can't congratulate another on a
/// shared device, and cleared by SignedInDataStore on sign-out.
enum BadgeLevelUpTracker {
    private static func key(_ userId: UUID) -> String { "pm_last_badge_tier_\(userId.uuidString)" }

    /// Returns the tier to celebrate, or nil when there is nothing new.
    static func tierIfAdvanced(to tier: BadgeTier, userId: UUID) -> BadgeTier? {
        let defaults = UserDefaults.standard
        let stored = defaults.string(forKey: key(userId))
        guard stored != tier.name else { return nil }
        defaults.set(tier.name, forKey: key(userId))

        // Nothing recorded yet: this is the first look at this account on
        // this device, so whatever tier they are in was already theirs.
        guard let stored else { return nil }

        // Beginner is where every account starts, so it can never be
        // reached — only left. The upward check below already makes this
        // unreachable (nothing ranks below index 0); it is stated outright
        // because "Beginner Level Achieved!" is absurd enough to be worth
        // a guard that doesn't depend on reading the next four lines.
        guard tier.name != BadgeLevels.tiers.first?.name else { return nil }

        // Only ever upward. Items can't be unpacked into a lower tier in
        // normal use, but a recount after leaving a shared trip can, and
        // "Congratulations, you dropped to Beginner" would be absurd.
        let order = BadgeLevels.tiers.map(\.name)
        guard let was = order.firstIndex(of: stored),
              let now = order.firstIndex(of: tier.name),
              now > was else { return nil }
        return tier
    }
}

/// The celebration itself: artwork in the middle of the screen, popped in,
/// held, gone.
///
/// Shown instead of a feed entry. A notification is for something you
/// might want to look at later; reaching a new level is worth a moment
/// now, and it is the only thing in this app that is purely a reward.
struct LevelUpCelebration: View {
    let tier: BadgeTier
    let onDismiss: () -> Void

    @State private var shown = false
    @State private var language = LanguageManager.shared
    /// The glow's own fade-in, kept off the card's spring. See `sunGlow`.
    @State private var glowIn = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Long enough to read and register, short enough that it never feels
    /// like something you have to dismiss.
    private static let holdSeconds: Double = 3.2

    var body: some View {
        ZStack {
            // Dims what is behind without hiding it, so the celebration
            // reads as something that happened on top of what you were
            // doing rather than a screen you navigated to.
            Color.black.opacity(shown ? 0.55 : 0)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            ZStack {
                /* Fades up at a fixed size rather than popping with the
                   card. Screen blend means this brightens whatever is
                   behind it, so scaling it scales a bright patch of the
                   screen underneath — which reads as the background
                   zooming in, not as the card arriving. The pop belongs
                   to the artwork alone. */
                sunGlow
                    .opacity(glowIn ? 1 : 0)

                card
                    .scaleEffect(shown ? 1 : 0.72)
                    .opacity(shown ? 1 : 0)
            }
            .onTapGesture { dismiss() }
        }
        .onAppear {
            // Spring, not easeOut: the slight overshoot is what makes it
            // read as a "pop" rather than a fade-in.
            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) { shown = true }
            startGlow()
            Task {
                try? await Task.sleep(for: .seconds(Self.holdSeconds))
                dismiss()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            language.tr("profile.badgeTier.levelUpNotification", ["level": localisedTierName])
        )
    }

    // MARK: - Sun glow

    /// Light behind the trophy: a warm halo that breathes, and a slow turn
    /// of rays behind it.
    ///
    /// Screen blend rather than plain opacity, because this is light, not
    /// paint — over the dimmed scrim it brightens what it covers instead
    /// of laying a translucent disc on top of it. Nothing here is
    /// hit-testable; tapping the glow is tapping the card.
    ///
    /// What made this read as the screen zooming in was the fade, not the
    /// size: a radial gradient's dim outer falloff crosses the threshold
    /// of visibility later than its core, so a slow fade-up grows a lit
    /// area outward even though nothing scales. Shrinking the glow hid
    /// that, but it also threw away the glow. So it comes up fast instead
    /// — 0.18s, off the card's spring — and there is no spread to watch.
    ///
    /// Driven by a TimelineView rather than two `repeatForever`
    /// animations, because those silently stopped running here. Recording
    /// the hold and reading the frames back showed the ring around the
    /// trophy pinned at the same brightness, to a tenth, for thirty
    /// straight frames — both the breath and the rotation frozen inside
    /// the blend group. A timeline recomputes every frame and can't be
    /// optimised away.
    private var sunGlow: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                /* Spokes, blurred until they read as light rather than as
                   a shape. A full revolution takes 24s — far longer than
                   the card is ever up — so it never reads as a spinner, it
                   just keeps the light from sitting still. */
                AngularGradient(colors: Self.raySpokes, center: .center)
                    .frame(width: 400, height: 400)
                    .blur(radius: 32)
                    .rotationEffect(.degrees(t * 15))
                    .opacity(0.34)

                RadialGradient(
                    colors: [
                        Color(hex: "f5c518").opacity(0.52),
                        Brand.green.opacity(0.24),
                        .clear,
                    ],
                    center: .center, startRadius: 6, endRadius: 200
                )
                .frame(width: 410, height: 410)
                /* The breath is in brightness, not size. Breathing the
                   scale would swell and shrink a lit patch of the screen
                   behind the card for as long as it is up — the same
                   background-zoom read, just slower. Light that brightens
                   and dims is what a glow does anyway. */
                .opacity(Self.breath(at: t))
            }
            .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }

    /// 0.62 → 1 and back on a 4.2-second cycle. Paused (Reduce Motion) the
    /// timeline stops handing out new dates, so this holds whatever value
    /// it last had — hence the `max`, which keeps a frozen glow from
    /// sticking at its dimmest.
    private static func breath(at t: TimeInterval) -> Double {
        max(0.82, 0.81 + 0.19 * sin(t * .pi / 2.1))
    }

    /// Twelve spokes: a warm stop alternating with a gap, with the first
    /// stop repeated at the end so the gradient closes seamlessly instead
    /// of showing a seam at 0°.
    private static let raySpokes: [Color] = {
        let warm = Color(hex: "ffd451")
        var colors = (0..<12).map { $0.isMultiple(of: 2) ? warm : Color.clear }
        colors.append(warm)
        return colors
    }()

    /// Fast, so the light is simply there rather than visibly growing.
    /// The breath and the rotation run themselves off the timeline.
    private func startGlow() {
        withAnimation(.easeOut(duration: 0.18)) { glowIn = true }
    }

    @ViewBuilder private var card: some View {
        if let uiImage = Self.celebrationArt(for: tier.name) {
            Image(uiImage: uiImage)
                .resizable().scaledToFit()
                .frame(maxWidth: 340)
                /* Deliberately no card, no corner radius, no border: the
                   art is a cut-out with a transparent background, so it
                   floats on the scrim. Framing it would draw a box around
                   empty space on three sides of the trophy. */
                .shadow(color: .black.opacity(0.45), radius: 28, y: 10)
        } else {
            // Every tier gets a celebration even where the illustrated
            // card doesn't exist yet: the tier's own badge, the same
            // wording, the same animation.
            composedCard
        }
    }

    private var composedCard: some View {
        VStack(spacing: 14) {
            if let badge = Self.bundledImage(Self.badgeAsset(for: tier.name)) {
                Image(uiImage: badge).resizable().scaledToFit().frame(width: 92, height: 92)
            } else {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 54)).foregroundStyle(Color(hex: "f5c518"))
            }
            VStack(spacing: 4) {
                Text(localisedTierName.uppercased())
                    .font(.blauerNue(.heavy, size: 24)).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(language.tr("profile.badgeTier.levelAchieved"))
                    .font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.green2)
            }
        }
        .padding(.horizontal, 34).padding(.vertical, 30)
        .background(
            LinearGradient(colors: [Brand.navyDeep, Brand.navy], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Brand.green.opacity(0.5), lineWidth: 2))
        .shadow(color: .black.opacity(0.45), radius: 28, y: 10)
    }

    private var localisedTierName: String {
        let key = "profile.badgeTier." + tier.name
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
        let translated = language.tr(key)
        // tr() returns the key itself when it has no entry.
        return translated == key ? tier.name : translated
    }

    private func dismiss() {
        guard shown else { return }
        withAnimation(.easeOut(duration: 0.22)) {
            shown = false
            glowIn = false  // on its own flag now, so it needs taking down too
        }
        Task {
            try? await Task.sleep(for: .milliseconds(240))
            onDismiss()
        }
    }

    // MARK: - Art

    /// The illustrated card for a tier, when one has been drawn.
    static func celebrationArt(for tierName: String) -> UIImage? {
        bundledImage("levelup_" + tierName.lowercased().replacingOccurrences(of: " ", with: "_"))
    }

    private static func badgeAsset(for tierName: String) -> String {
        "badge_" + tierName.lowercased().replacingOccurrences(of: " ", with: "_")
    }

    private static var cache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else { return nil }
        cache[name] = image
        return image
    }
}
