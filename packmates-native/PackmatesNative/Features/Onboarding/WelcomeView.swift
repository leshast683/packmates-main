import SwiftUI

/// Port of welcome.html's `.left` panel — the logged-out landing screen.
///
/// Only `.left` is ported on purpose: welcome.html is a two-column desktop
/// layout whose entire right panel (the Santorini mock-up card, the
/// "14 Days Away" / weather badges and the 12K/48K/4.9★ stats row) is
/// `display:none` below 768px, and the three emoji feature pills are hidden
/// there too — swapped for the animated packing-icon carousel below. A
/// phone only ever sees this column, so this is the whole page at phone
/// width, not a reduction of it.
///
/// The page is deliberately English-only — `grep -c data-i18n welcome.html`
/// is 0 and there is no `welcome.*` key namespace in lib/i18n.js. The two
/// CTAs borrow the auth namespace, which is translated, exactly as the
/// previous stub did.
struct WelcomeView: View {
    @State private var language = LanguageManager.shared

    var body: some View {
        NavigationStack {
            /* The background goes on as a `.background` modifier, NOT as a
               ZStack sibling. As a sibling, the 700pt orb circle made the
               ZStack 700pt wide — GeometryReader then reported 700, the
               content was laid out that wide, and the ScrollView centred
               it, shunting the whole page ~90pt off the left edge. A
               background can never grow its primary view. */
            Group {
                GeometryReader { geo in
                    // welcome.html's mobile `.left` uses 8% horizontal
                    // padding rather than a fixed inset.
                    let pad = geo.size.width * 0.08
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 16) {
                            logoRow
                            headline
                            carousel
                            ctas
                            footer(width: geo.size.width - pad * 2)
                        }
                        /* Pinned to the viewport width on purpose. Without
                           it the footer's four long links make the column
                           wider than the screen, and a ScrollView centres
                           content that overflows — which shunted the whole
                           page off the left edge. */
                        .frame(width: geo.size.width - pad * 2, alignment: .leading)
                        .padding(.horizontal, pad)
                        /* Web uses `calc(44px + safe-area-top)`, but the
                           safe area is already accounted for natively, so
                           44 on top of it sat the logo far down the screen.
                           Zero overcorrected: the logo then sat hard under
                           the clock with nothing between them. */
                        .padding(.top, 14)
                        .padding(.bottom, 20)
                    }
                }
            }
            .background(background)
            .toolbar(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    // MARK: Background

    /// `linear-gradient(160deg, #0d3347, #082233)` plus the three fixed
    /// blurred orbs. The orbs drift on desktop but `@media (max-width:768px)`
    /// sets `animation: none`, so on a phone they're static — no timer here.
    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [Brand.navyDeep, Color(hex: "082233")],
                startPoint: UnitPoint(x: 0.17, y: 0), endPoint: UnitPoint(x: 0.83, y: 1)
            )
            orb(size: 700, color: Color(hex: "1a5878").opacity(0.55), x: -100, y: -200, anchor: .topLeading)
            orb(size: 450, color: Color(hex: "2272a0").opacity(0.35), x: 50, y: 0, anchor: .trailing)
            orb(size: 500, color: Brand.green.opacity(0.14), x: 0, y: 150, anchor: .bottom)
        }
        .clipped()
        .ignoresSafeArea()
    }

    private func orb(size: CGFloat, color: Color, x: CGFloat, y: CGFloat, anchor: Alignment) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, .clear], center: .center, startRadius: 0, endRadius: size * 0.35))
            .frame(width: size, height: size)
            .blur(radius: 80)
            .offset(x: x, y: y)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: anchor)
            .allowsHitTesting(false)
    }

    // MARK: Header

    private var logoRow: some View {
        HStack(spacing: 11) {
            Image("LaunchIcon")
                .resizable().scaledToFit()
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
            // `.logo-name` is uppercased in CSS with 0.18em tracking.
            Text("PACKMATES AI")
                .font(.blauerNue(.bold, size: 14.4))
                .tracking(2.6)
                .foregroundStyle(.white)
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                PulsingDot()
                Text("Smart Travel Companion")
                    .font(.montserrat(.bold, size: 9.6))
                    .tracking(2.1)
                    .foregroundStyle(Brand.green2)
            }
            /* 44px on web, where the headline is vertically centred in a
               fixed-height column and needs the breathing room. Scrolling
               natively, it just read as a hole between the eyebrow and the
               title. */
            .padding(.bottom, 6)

            /* Four hard-wrapped lines, with "Smarter" gradient-filled —
               `.line-accent` is a background-clip:text gradient in CSS.
               Written as one Text per line so the gradient applies to that
               line alone and `line-height:1.0` is exact. */
            VStack(alignment: .leading, spacing: 0) {
                titleLine("Pack")
                titleLine("Smarter", gradient: true)
                titleLine("Travel")
                titleLine("Together")
            }
            .padding(.bottom, 34)

            /* The canonical product description, word for word the same
               sentence welcome.html's hero carries and the one in the
               site's schema and llms.txt. One product, one description —
               the two clients disagreeing is what sent AI assistants off
               describing a stale version of this app. */
            Text(language.tr("welcome.canonicalIntro"))
                .font(.montserrat(size: 14.08))
                .foregroundStyle(.white.opacity(0.45))
                .lineSpacing(10)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 28)

            /* 296 catalogue entries, so "over 290" is true and stays true
               as items are added. Localised alongside the paragraph above:
               a translated hero followed by an English line reads worse
               than either on its own. */
            Text(language.tr("welcome.itemsLine"))
                .font(.montserrat(.semibold, size: 12.48))
                .foregroundStyle(Brand.green2)
        }
    }

    @ViewBuilder
    private func titleLine(_ text: String, gradient: Bool = false) -> some View {
        let base = Text(text)
            .font(.blauerNue(.bold, size: 44.8))
            .tracking(-1.34)                       // -0.03em at 44.8px
        if gradient {
            base.foregroundStyle(
                LinearGradient(
                    colors: [Brand.green, Brand.green2, Color(hex: "a8e063")],
                    startPoint: .leading, endPoint: .trailing
                )
            )
        } else {
            base.foregroundStyle(.white)
        }
    }

    // MARK: Carousel

    private var carousel: some View {
        PackingIconCarousel()
            .padding(.top, 10)
            /* Web's `.pa-widget--mobile` uses 56px here, but that's inside a
               column that stretches to fill a fixed-height viewport. In the
               scrolling native layout the same value — on top of the 28pt
               the widget already reserves for the cursor and the stack's own
               28pt spacing — left a conspicuous ~112pt hole above the two
               buttons. */
            .padding(.bottom, 0)
    }

    // MARK: Actions

    private var ctas: some View {
        HStack(spacing: 10) {
            NavigationLink {
                LoginView()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 13, weight: .bold))
                    Text(language.tr("login.signIn"))
                        .font(.montserrat(.bold, size: 13.12))
                }
                .foregroundStyle(.white)
                .padding(.vertical, 14).padding(.horizontal, 30)
                .background(Brand.green, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            NavigationLink {
                SignupView()
            } label: {
                Text(language.tr("signup.createAccountBtn"))
                    .font(.montserrat(.bold, size: 13.12))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.vertical, 13).padding(.horizontal, 22)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Footer

    /* Two explicit rows, matching welcome.html's own comment that the split
       is deliberate so "Support" always sits beside Terms and Privacy. The
       ToolPotion directory badge is web-only SEO and is dropped. */
    /* `.footer-links-row` is `flex-wrap` on web and the first row genuinely
       wraps at phone width — four long labels don't fit on one line. Split
       explicitly rather than squeezing them, which is what the row actually
       does in a mobile browser. */
    private static let footerRows = [
        [("Packing Guide", "packing-guide.html"), ("Packing Assistant", "packing-assistant.html")],
        [("Packing List App", "packing-list-app.html"), ("Shared Packing List", "shared-packing-list-app.html")],
        [("Blog", "blog.html"), ("Privacy", "privacy.html"),
         ("Terms", "terms.html"), ("Support", "support.html")],
    ]

    private func footer(width: CGFloat) -> some View {
        VStack(spacing: 10) {
            ForEach(Self.footerRows.indices, id: \.self) { i in
                footerLinks(Self.footerRows[i])
            }
            Text("© 2025 Packmates AI")
                .font(.montserrat(.medium, size: 9.92))
                .foregroundStyle(.white.opacity(0.18))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    private func footerLinks(_ links: [(String, String)]) -> some View {
        HStack(spacing: 16) {
            ForEach(links, id: \.0) { label, page in
                Link(label, destination: URL(string: "https://packmatesai.com/\(page)")!)
                    .font(.montserrat(.medium, size: 9.92))
                    .foregroundStyle(.white.opacity(0.25))
                    .lineLimit(1)
            }
        }
    }
}

/// `.eyebrow-dot` — 6px circle, `pulse 2.4s ease-in-out infinite`
/// (opacity 1→0.5, scale 1→0.7 at the midpoint).
private struct PulsingDot: View {
    @State private var on = false

    var body: some View {
        Circle()
            .fill(Brand.green)
            .frame(width: 6, height: 6)
            .opacity(on ? 0.5 : 1)
            .scaleEffect(on ? 0.7 : 1)
            /* Explicit withAnimation rather than `.animation(_:value:)`.
               The modifier form attached the repeating animation to the
               view's whole transaction, and inside the ScrollView that
               animated its POSITION too — the dot detached from its row
               and drifted to the far left of the screen. */
            .onAppear {
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    on = true
                }
            }
    }
}

/// Port of welcome.html's `.pa-widget` — a strip of packing-item icons that
/// scrolls one tile at a time while a little cursor taps the middle one.
///
/// On phone this replaces the three emoji feature pills entirely, so it's
/// the visual centrepiece rather than decoration.
///
/// The web version keeps a buffer of 3 off-screen tiles, animates the row
/// left by exactly that buffer, then silently drops the consumed tiles and
/// resets the transform — the classic seamless loop. Same approach here.
private struct PackingIconCarousel: View {
    private static let tile: CGFloat = 59
    private static let gap: CGFloat = 8
    private static let step = tile + gap          // 67, matching STEP in the JS
    private static let visible = 5
    private static let buffer = 3

    /* welcome.html's own pool, keyed by PACKING_ICONS key rather than by
       item name.

       Item names were the obvious choice and quietly rotted: resolving
       them went through assetNameForCustomItem, which searches ITEM_DB, so
       the moment Drone moved off the required list onto the "Just in case"
       shelf its tile went blank — the artwork was still bundled, just no
       longer reachable by that route. Icon keys are stable whatever the
       catalogue does. "smart_watch" is deliberately distinct from "watch":
       both exist, and the pool shows both. */
    private static let pool = [
        "shampoo", "ski_jacket", "watch", "drone", "makeup_palette", "perfume",
        "blazer", "heels", "poncho", "jumpsuit", "floral_top", "tshirt",
        "tote_bag", "cash", "notebook", "backpack", "shaving_cream",
        "swimming_trunks", "ski_boots", "action_camera", "belt", "smart_watch",
        "sun_hat", "headphones", "waterproof_phone_case", "body_glitter",
        "aqua_shoes", "snorkel_set",
    ]

    @State private var items: [String] = []
    @State private var bag: [String] = []
    @State private var offset: CGFloat = 0
    @State private var activeIndex: Int?
    @State private var cursorTapping = false
    @State private var timer: Timer?

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: Self.gap) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, name in
                    tileView(name: name, active: index == activeIndex)
                }
            }
            .offset(x: offset)
            .frame(width: Self.step * CGFloat(Self.visible) - Self.gap, alignment: .leading)
            .clipped()

            CursorArrow()
                .frame(width: 20, height: 24)
                .offset(x: 142, y: 62)
                .offset(y: cursorTapping ? -24 : 0)
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
        }
        .frame(height: Self.tile + 28, alignment: .topLeading)
        .onAppear(perform: start)
        .onDisappear { timer?.invalidate(); timer = nil }
    }

    private func tileView(name: String, active: Bool) -> some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(active ? Brand.green.opacity(0.18) : Color.white.opacity(0.28))
            .frame(width: Self.tile, height: Self.tile)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(active ? Brand.green2.opacity(0.78) : .white.opacity(0.13), lineWidth: 1)
            )
            .overlay {
                if let asset = PackingIconNames.byIconKey[name],
                   let image = UIImage(named: asset) {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: 35, height: 35)
                }
            }
            // `.pa-icon.active`'s 6px green ring.
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Brand.green.opacity(active ? 0.14 : 0), lineWidth: 6)
            )
            .animation(.easeOut(duration: 0.14), value: active)
    }

    // MARK: Loop

    private func start() {
        guard items.isEmpty else { return }
        items = (0..<(Self.visible + Self.buffer)).map { _ in next() }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 2.2, repeats: true) { _ in
            Task { @MainActor in tick() }
        }
    }

    /// Shuffled pool consumed without repeats, reshuffled when exhausted —
    /// so the same icon can't appear twice in one screenful.
    private func next() -> String {
        if bag.isEmpty { bag = Self.pool.shuffled() }
        return bag.removeLast()
    }

    private func tick() {
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.29)) { cursorTapping = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.29) {
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.29)) { cursorTapping = false }
        }
        // The cursor taps the middle of the five visible tiles.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) { activeIndex = 2 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.37) {
            activeIndex = nil
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.52)) {
                offset = -Self.step * CGFloat(Self.buffer)
            }
        }
        // Drop the consumed tiles and snap back with no animation, so the
        // strip appears to scroll forever.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.91) {
            guard items.count > Self.buffer else { return }
            items.removeFirst(Self.buffer)
            items.append(contentsOf: (0..<Self.buffer).map { _ in next() })
            var tx = Transaction(); tx.disablesAnimations = true
            withTransaction(tx) { offset = 0 }
        }
    }
}

/// The little white arrow cursor, traced from welcome.html's inline SVG
/// path (`M2 2L2 18L6 14L8.5 21L11 20L8.5 13L14 13L2 2Z` in a 20×24 box).
private struct CursorArrow: View {
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 2, y: 2))
            p.addLine(to: CGPoint(x: 2, y: 18))
            p.addLine(to: CGPoint(x: 6, y: 14))
            p.addLine(to: CGPoint(x: 8.5, y: 21))
            p.addLine(to: CGPoint(x: 11, y: 20))
            p.addLine(to: CGPoint(x: 8.5, y: 13))
            p.addLine(to: CGPoint(x: 14, y: 13))
            p.closeSubpath()
        }
        .fill(.white)
        .overlay(
            Path { p in
                p.move(to: CGPoint(x: 2, y: 2))
                p.addLine(to: CGPoint(x: 2, y: 18))
                p.addLine(to: CGPoint(x: 6, y: 14))
                p.addLine(to: CGPoint(x: 8.5, y: 21))
                p.addLine(to: CGPoint(x: 11, y: 20))
                p.addLine(to: CGPoint(x: 8.5, y: 13))
                p.addLine(to: CGPoint(x: 14, y: 13))
                p.closeSubpath()
            }
            .stroke(Color(hex: "0d2030"), lineWidth: 1.4)
        )
    }
}

#Preview {
    WelcomeView()
}
