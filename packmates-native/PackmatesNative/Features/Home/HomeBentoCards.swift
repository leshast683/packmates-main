import SwiftUI
import UIKit

/// The Home dashboard's bento cards — one view per card in index.html's
/// `#bentoGrid`, stacked to a single column to match the real mobile-width
/// CSS (`@media max-width:640px`), which also hides the luggage/baggage
/// card and the hero's right-side ring entirely. Quick Actions is omitted
/// altogether, matching index.js's own native/mobile-app detection, which
/// never renders it there.
struct HeroCardView: View {
    let trip: Trip?
    let isPast: Bool
    let daysLabel: String
    @State private var language = LanguageManager.shared
    /// Must be applied INSIDE this view, before its own clipShape - an
    /// outer caller doing `.frame(width:)` on a HeroCardView instance
    /// only clips the already-rendered pixels after this view's own
    /// AsyncImage/clipShape decisions (made against the wrong, oversized
    /// ideal width) are already baked in, which still looked identical to
    /// the original bleed bug even with that outer constraint in place.
    let width: CGFloat

    /// Port of index.css's .bc-hero-chip — semi-transparent pill, bold
    /// uppercase, not the plain-case softer chip this used to be.
    private func activityChip(_ activity: String) -> some View {
        Text(activity.uppercased())
            .font(.montserrat(.bold, size: 9.5)).tracking(0.6)
            .padding(.horizontal, 11).padding(.vertical, 5)
            .background(.white.opacity(0.16), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.28), lineWidth: 1))
            .foregroundStyle(.white)
    }

    var body: some View {
        ZStack {
            if let trip, let imageUrl = trip.imageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Brand.navyDeep
                    }
                }
            } else {
                Brand.navyDeep
            }

            LinearGradient(
                colors: [Color.black.opacity(0.75), Brand.navyDeep.opacity(0.3), Brand.navyDeep.opacity(0)],
                startPoint: .bottom, endPoint: .top
            )

            if let trip {
                // Port of .bc-hero's justify-content:center - the name/
                // destination/dates block sits vertically centered on the
                // leading edge, not pinned to the bottom, with the
                // activity chips anchored separately near the bottom
                // edge (web's .bc-hero-chips--bottom) regardless of where
                // this centered block lands.
                VStack(alignment: .leading, spacing: 8) {
                    Text(trip.name?.isEmpty == false ? trip.name! : trip.destination)
                        .font(.blauerNue(.heavy, size: 28))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                    // Full white with a soft halo plus a tight shadow, the
                    // same two-shadow trick ExploreCardView uses: these sat
                    // at 60-70% white over a photo, which washed out against
                    // a bright sky. The pin is the profile page's shape
                    // (a port of the site's own SVG), not an SF Symbol.
                    HStack(spacing: 5) {
                        LocationPinIcon()
                            .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .frame(width: 13, height: 13)
                        Text(trip.destination).font(.montserrat(.medium, size: 14))
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                    .shadow(color: .black.opacity(0.5), radius: 2)
                    Text(dateRangeText(trip))
                        .font(.montserrat(size: 12.5))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                        .shadow(color: .black.opacity(0.5), radius: 2)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

                if !trip.activityCategories.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(trip.activityCategories.prefix(5), id: \.self) { activity in
                            activityChip(activity)
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
            } else {
                VStack(spacing: 16) {
                    Image("LaunchIcon")
                        .resizable().scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(radius: 8)
                    VStack(spacing: 6) {
                        Text(language.tr("dash.hero.noTripTitle"))
                            .font(.blauerNue(.heavy, size: 20))
                            .foregroundStyle(.white)
                        Text(language.tr("dash.hero.noTripSubtitle"))
                            .font(.montserrat(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                    }
                    Text(language.tr("dash.hero.createFirstTrip"))
                        .font(.montserrat(.bold, size: 13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22).padding(.vertical, 11)
                        .background(Brand.green, in: RoundedRectangle(cornerRadius: 10))
                }
                .frame(maxWidth: .infinity)
                .padding(32)
            }

        }
        // Without an explicit width here (before clipShape), an
        // AsyncImage photo's native pixel width (often 1000pt+) can leak
        // upward as this ZStack's own ideal width during layout -
        // `.frame(maxWidth: .infinity)` alone isn't enough since it only
        // expands to fill a width it's actually proposed, and nothing
        // upstream (NavigationLink's own label measurement) was giving it
        // a firm one.
        .frame(width: width, alignment: .leading)
        .frame(height: 260)
        // The status chip and Share share one centred row, so the chip sits
        // on the same line as the share icon rather than a few points above
        // it. Both are applied as an .overlay on the ALREADY width/height-
        // constrained view (not as children inside the ZStack above) -
        // anything anchored toward the trailing edge directly inside that
        // ZStack renders nowhere at all (confirmed with a plain,
        // unconditional Circle, and again with an HStack+Spacer pushing to
        // the trailing edge), while this outer-overlay approach (the same
        // pattern ContactSupportSheet's closeButton already uses
        // successfully) works correctly.
        .overlay(alignment: .top) {
            if let trip {
                HStack(alignment: .center, spacing: 8) {
                    statusChip
                    Spacer(minLength: 8)
                    ShareLink(item: Self.shareURL(for: trip)) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(.white.opacity(0.18), in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.3), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.14), radius: 14, y: 8)
    }

    /// ACTIVE TRIP / PAST TRIP. White label on a tinted scrim: the label
    /// used to take the state colour too, which barely separated from the
    /// scrim over a photo. The dot still carries the state colour.
    private var statusChip: some View {
        HStack(spacing: 6) {
            if !isPast {
                Circle().fill(Color(hex: "7dd94a")).frame(width: 6, height: 6)
            }
            Text((isPast ? language.tr("dash.pastTrip") : language.tr("dash.activeTripFull")).uppercased())
                .font(.montserrat(.bold, size: 9))
                .tracking(1.2)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(
            (isPast ? Color(hex: "e67e22") : Color(hex: "5f9d30")).opacity(0.3),
            in: RoundedRectangle(cornerRadius: 6)
        )
    }

    private func dateRangeText(_ trip: Trip) -> String {
        guard let from = trip.fromDate, let to = trip.toDate else { return language.tr("dash.datesNotSet") }
        return "\(Self.display(from)) — \(Self.display(to))"
    }

    static func shareURL(for trip: Trip) -> URL {
        let code = trip.inviteCode ?? trip.id
        let encoded = code.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? code
        return URL(string: "https://packmatesai.com/joinTrip.html?code=\(encoded)") ?? URL(string: "https://packmatesai.com")!
    }

    static func display(_ isoDate: String) -> String {
        let parts = isoDate.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]) else { return isoDate }
        let names = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(names[month]) \(day)"
    }
}

struct ProgressCardView: View {
    let pct: Int
    let packed: Int
    let total: Int
    @State private var language = LanguageManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(language.tr("dash.progress.label").uppercased())
                .font(.montserrat(.bold, size: 9))
                .tracking(1.6)
                .foregroundStyle(.white.opacity(0.55))

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(pct)%")
                        .font(.blauerNue(.heavy, size: 26))
                        .foregroundStyle(.white)
                    Text(total > 0 ? language.tr("dash.progress.itemsSub", ["packed": "\(packed)", "total": "\(total)"]) : language.tr("dash.progress.createTripToStart"))
                        .font(.montserrat(size: 10))
                        .foregroundStyle(.white.opacity(0.62))
                }
                Spacer()
                ProgressRing(pct: pct, size: 46, stroke: 4)
            }

            RoundedRectangle(cornerRadius: 99)
                .fill(.white.opacity(0.2))
                .frame(height: 2)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 99)
                            .fill(.white)
                            .shadow(color: .white.opacity(0.4), radius: 4)
                            .frame(width: geo.size.width * CGFloat(pct) / 100)
                    }
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [Color(hex: "1a4a08"), Color(hex: "2d6a10"), Brand.green, Color(hex: "7cc63e")],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: Color(hex: "2d6a10").opacity(0.3), radius: 12, y: 6)
    }
}

/// Port of index.js's `ring()` SVG generator — a gradient-stroked circular
/// progress indicator with a round cap, same visual recipe (just drawn
/// with SwiftUI shapes instead of inline SVG).
struct ProgressRing: View {
    let pct: Int
    let size: CGFloat
    let stroke: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.09), lineWidth: stroke)
            Circle()
                .trim(from: 0, to: CGFloat(pct) / 100)
                .stroke(
                    LinearGradient(colors: [Color(hex: "7cc63e"), Color(hex: "4d8225")], startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: stroke, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text("\(pct)%")
                .font(.montserrat(.bold, size: size >= 90 ? 15 : 13))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

struct WeatherCardView: View {
    let destination: String?
    let weather: DashboardWeatherService.CurrentWeather?
    @State private var language = LanguageManager.shared
    @State private var tempUnit = TempUnitManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let destination, let weather {
                HStack(spacing: 5) {
                    // Same pin as the profile page and the hero card above,
                    // rather than a third shape from SF Symbols.
                    LocationPinIcon()
                        .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        .frame(width: 11, height: 11)
                    Text(destination.uppercased()).font(.montserrat(.bold, size: 10)).tracking(0.5)
                }
                .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 14) {
                    AnimatedWeatherIcon(emoji: weather.icon, code: weather.code, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tempUnit.formatTemp(weather.temp)).font(.blauerNue(.heavy, size: 26)).foregroundStyle(.white)
                        Text(conditionLabel(weather.code)).font(.montserrat(size: 12)).foregroundStyle(.white.opacity(0.85))
                        Text(language.tr("dash.weather.feelsLikeValue", ["temp": tempUnit.formatTemp(weather.feelsLike, withUnit: false)])).font(.montserrat(size: 10)).foregroundStyle(.white.opacity(0.65))
                    }
                    Rectangle().fill(.white.opacity(0.18)).frame(width: 1).frame(maxHeight: .infinity)
                    VStack(alignment: .leading, spacing: 7) {
                        weatherStat(icon: "thermometer.medium", label: language.tr("dash.weather.feelsLike"), value: tempUnit.formatTemp(weather.feelsLike, withUnit: false))
                        weatherStat(icon: "humidity", label: language.tr("dash.weather.humidity"), value: "\(weather.humidity)%")
                        weatherStat(icon: "wind", label: language.tr("dash.weather.wind"), value: "\(weather.wind) mph")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !weather.days.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(weather.days.prefix(7), id: \.label) { day in
                            VStack(spacing: 3) {
                                Text(day.label).font(.montserrat(size: 9)).foregroundStyle(.white.opacity(0.7))
                                Text(day.icon).font(.system(size: 16))
                                Text(tempUnit.formatTemp(day.hi, withUnit: false)).font(.montserrat(.medium, size: 11)).foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            } else {
                Text(language.tr("dash.weather.label").uppercased()).font(.montserrat(.bold, size: 9)).tracking(1.6).foregroundStyle(.white.opacity(0.5))
                VStack(spacing: 6) {
                    Text("☀️").font(.system(size: 36))
                    Text(language.tr("dash.weather.planTripFirst")).font(.montserrat(.medium, size: 13)).foregroundStyle(.white)
                    Text(language.tr("dash.weather.noDestination")).font(.montserrat(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [Color(hex: "033d3d"), Brand.tealA, Color(hex: "4ecece")], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: Brand.tealA.opacity(0.25), radius: 12, y: 4)
    }

    /// Port of web's .bc-weather-stat row: icon+label on the left, value on
    /// the right - label was previously accepted but never actually drawn.
    private func weatherStat(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10))
                Text(label).font(.montserrat(.medium, size: 10.5))
            }
            .foregroundStyle(.white.opacity(0.65))
            Spacer(minLength: 8)
            Text(value).font(.montserrat(.bold, size: 11)).foregroundStyle(.white)
        }
    }

    private func conditionLabel(_ code: Int) -> String {
        switch code {
        case 0: language.tr("dash.weather.cond.sunny")
        case 1: language.tr("dash.weather.cond.mostlySunny")
        case 2: language.tr("dash.weather.cond.partlyCloudy")
        case 3: language.tr("dash.weather.cond.cloudy")
        case 45, 48: language.tr("dash.weather.cond.foggy")
        case 51, 53: language.tr("dash.weather.cond.drizzle")
        case 55: language.tr("dash.weather.cond.drizzle")
        case 61: language.tr("dash.weather.cond.lightRain")
        case 63: language.tr("dash.weather.cond.rain")
        case 65: language.tr("dash.weather.cond.heavyRain")
        case 71: language.tr("dash.weather.cond.lightSnow")
        case 73: language.tr("dash.weather.cond.snow")
        case 75: language.tr("dash.weather.cond.heavySnow")
        case 80, 81: language.tr("dash.weather.cond.showers")
        case 82: language.tr("dash.weather.cond.heavyShowers")
        case 95, 96, 99: language.tr("dash.weather.cond.thunderstorm")
        default: language.tr("dash.weather.currentConditions")
        }
    }
}

struct VideoCardView: View {
    let videoURL: URL
    let destination: String?
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LoopingVideoPlayer(url: videoURL)
            LinearGradient(colors: [Color.black.opacity(0.08), Color.black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text(destination == nil ? "Ready to start packing?" : "Keep packing")
                    .font(.montserrat(.bold, size: 15))
                    .foregroundStyle(.white)
                if let destination {
                    Text(destination).font(.montserrat(.medium, size: 12)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(20)
        }
        // Same fix as HeroCardView above - without an explicit width here
        // (before clipShape), the video layer's native resolution can
        // leak upward as this ZStack's ideal width.
        .frame(width: width, alignment: .leading)
        .frame(height: 180)
        .background(Color(hex: "071e2a"))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

struct PopularChipView: View {
    let item: PopularItem

    var body: some View {
        VStack(spacing: 6) {
            Circle()
                .fill(item.circleBg)
                .frame(width: 42, height: 42)
                .overlay {
                    if let asset = PackingIcons.assetNameForCustomItem(item.name), UIImage(named: asset) != nil {
                        Image(asset).resizable().scaledToFit().frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "bag.fill").foregroundStyle(item.barColor).font(.system(size: 15))
                    }
                }
            Text(item.name)
                .font(.montserrat(.bold, size: 10))
                .foregroundStyle(Brand.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(height: 22)
            RoundedRectangle(cornerRadius: 99)
                .fill(Brand.border)
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 99).fill(item.barColor).frame(width: geo.size.width * CGFloat(item.pct) / 100)
                    }
                }
        }
        .frame(width: 90, height: 96)
        .padding(.top, 11).padding(.horizontal, 8).padding(.bottom, 8)
        .overlay(alignment: .topTrailing) {
            Text("\(item.pct)%")
                .font(.montserrat(.bold, size: 9))
                .foregroundStyle(Brand.green)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Brand.green.opacity(0.13), in: RoundedRectangle(cornerRadius: 6))
                .padding(9)
        }
        .background(Brand.surface)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Brand.border, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

struct ExploreCardView: View {
    let destination: DiscoverDestination

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let uiImage = Self.bundledPhoto(destination.img) {
                Image(uiImage: uiImage).resizable().scaledToFill().frame(width: 150, height: 205)
            } else {
                LinearGradient(colors: CSSGradientParser.hexColors(from: destination.fallback), startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            // Bright skies behind the text (Paris, New York, Dubai, Rome,
            // Barcelona) made shadow-only text unreadable — a very light
            // safety-net scrim guarantees contrast on every photo without
            // looking like a visible dark bar the way the first attempt did.
            LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .bottom, endPoint: .top)
                .frame(height: 60)
                .frame(maxHeight: .infinity, alignment: .bottom)
            VStack(alignment: .leading, spacing: 3) {
                Text(destination.name)
                    .font(.montserrat(.bold, size: 18))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.9), radius: 5, y: 1)
                    .shadow(color: .black.opacity(0.9), radius: 1, y: 0)
                Text(destination.country.uppercased())
                    .font(.montserrat(.bold, size: 10))
                    .tracking(1)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.9), radius: 4, y: 1)
                    .shadow(color: .black.opacity(0.9), radius: 1, y: 0)
            }
            .padding(14)
        }
        .frame(width: 150, height: 205)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.13), radius: 10, y: 4)
    }

    private static func bundledPhoto(_ filename: String) -> UIImage? {
        let name = (filename as NSString).lastPathComponent.replacingOccurrences(of: ".jpg", with: "")
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}

struct TripGridCardView: View {
    let owned: OwnedTrip
    let isActive: Bool
    let isPast: Bool
    let daysLabel: String
    /// Asks the OWNER to confirm. The confirmation used to live here, and
    /// it could not survive: this card is a LazyVGrid cell rebuilt every
    /// time the trip list reloads (a packing change on another tab is
    /// enough), and the rebuild dismissed the dialog in the same frame it
    /// appeared — the flag went true then false and the tap looked like it
    /// had done nothing. HomeView's own state is not rebuilt, so the
    /// dialog lives there now.
    let onDeleteRequested: () -> Void
    /// Called when a card that is NOT the current trip is tapped. Web
    /// switches to it rather than opening it — see HomeViewModel.makeCurrent.
    let onSelectRequested: () -> Void

    @State private var language = LanguageManager.shared

    private var shareURL: URL {
        let code = owned.trip.inviteCode ?? owned.trip.id
        let encoded = code.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? code
        return URL(string: "https://packmatesai.com/joinTrip.html?code=\(encoded)") ?? URL(string: "https://packmatesai.com")!
    }

    var body: some View {
        // Share and delete do not overlap a link ANYWHERE in this card.
        // Putting them inside the link's label gave every tap to the link;
        // layering them over it in a ZStack still did, so tapping the bin
        // opened the trip. The link is now two plain siblings — the photo
        // block and the dates text — and the controls occupy their own
        // part of the bottom row, where nothing else can claim the tap.
        VStack(alignment: .leading, spacing: 0) {
            /* Two behaviours, as on web: the current trip opens, any
               other one becomes current. Before this every card opened,
               so the only way to change the active trip was whichever
               one the app had picked for you. */
            if isActive {
                NavigationLink(value: HomeRoute.tripOverview(owned.trip.id)) {
                    cardHeader
                }
                .buttonStyle(.plain)
            } else {
                Button(action: onSelectRequested) { cardHeader }
                    .buttonStyle(.plain)
            }

            HStack {
                if isActive {
                    NavigationLink(value: HomeRoute.tripOverview(owned.trip.id)) {
                        datesRow
                    }
                    .buttonStyle(.plain)
                } else {
                    Button(action: onSelectRequested) { datesRow }
                        .buttonStyle(.plain)
                }
                Spacer(minLength: 8)
                actionButtons
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .background(Brand.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 16).stroke(Brand.green.opacity(0.45), lineWidth: 2)
            }
        }
        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            ShareLink(item: shareURL) {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 10, weight: .bold))
                    Text(language.tr("dash.share")).font(.montserrat(.bold, size: 11))
                }
                .foregroundStyle(Brand.greenDark)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Brand.green.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)

            Button(action: onDeleteRequested) {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: "c0392b"))
                    .frame(width: 28, height: 28)
                    .background(Brand.bg, in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
        }
    }

    /// Photo + trip name: the tappable upper half of the card.
    private var cardHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The badge used to be a sibling inside a ZStack over the photo,
            // and it never appeared: a .scaledToFill() AsyncImage reports its
            // native pixel width, that width became the ZStack's, and the
            // oversized stack got centre-aligned inside this card — so its
            // top-leading corner, badge and all, sat outside the .clipped()
            // region. HeroCardView and VideoCardView work around the same
            // leak by taking an explicit width. Here the photo goes in a
            // .background instead, which can never grow its primary view, so
            // the fixed-size container defines the bounds and the badge is
            // an overlay inside them.
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 110)
                .background {
                    Group {
                        if let urlString = owned.trip.imageUrl, let url = URL(string: urlString) {
                            AsyncImage(url: url) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() } else { Brand.border }
                            }
                        } else if let placeholder = Self.placeholderTripImage {
                            Image(uiImage: placeholder).resizable().scaledToFill()
                        } else {
                            Brand.border
                        }
                    }
                    .saturation(isPast ? 0.65 : 1)
                    .brightness(isPast ? -0.12 : 0)
                }
                .clipped()
                /* .clipped() clips DRAWING, not hit-testing. A landscape
                   photo scaledToFill into a 110pt-tall frame is ~247pt
                   tall, so it overhangs ~68pt above and below — and the
                   enclosing link kept taking taps out there, over the card
                   ABOVE this one. That is why the bin on another trip did
                   nothing: the tap never reached it, it opened the active
                   trip instead. Pin the hit region to the frame. */
                .contentShape(Rectangle())
                .overlay(alignment: .topLeading) { badge }

            Text(owned.trip.name?.isEmpty == false ? owned.trip.name! : owned.trip.destination)
                .font(.blauerNue(.heavy, size: 15))
                .foregroundStyle(Brand.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
        }
        // Belt and braces with the photo's own: the whole label takes taps
        // only inside its laid-out frame, never from a neighbouring card.
        .contentShape(Rectangle())
    }

    /// Dates and the days-away chip — the other half of the link, sharing
    /// the bottom row with Share and delete.
    private var datesRow: some View {
        HStack(spacing: 4) {
            Text(dateRangeText(owned.trip)).font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
            if !daysLabel.isEmpty {
                Text("·").foregroundStyle(Brand.textTertiary)
                Text(daysLabel).font(.montserrat(.medium, size: 11)).foregroundStyle(isPast ? Color(hex: "e67e22") : Brand.greenDark)
            }
        }
        .lineLimit(1)
        .contentShape(Rectangle())
    }

    /// Port of index.css's .trip-card-badge. The web's third state,
    /// `--switch`, is `opacity: 0` until the card is hovered, so on a touch
    /// screen its resting appearance is no badge at all — showing a
    /// permanent "SWITCH" chip here would read as a difference from the web,
    /// not a match.
    @ViewBuilder private var badge: some View {
        if isPast || isActive {
            Text((isPast ? language.tr("dash.pastTrip") : language.tr("dash.tripCard.active")).uppercased())
                .font(.montserrat(.bold, size: 9))
                .tracking(0.9)
                .foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(
                    isPast ? Color(hex: "e67e22") : Brand.green,
                    in: RoundedRectangle(cornerRadius: 6)
                )
                .padding(10)
        }
    }

    private func dateRangeText(_ trip: Trip) -> String {
        guard let from = trip.fromDate, let to = trip.toDate else { return language.tr("dash.datesNotSet") }
        return "\(HeroCardView.display(from)) – \(HeroCardView.display(to))"
    }

    // Loose bundle file, not an asset-catalog entry — same loading
    // mechanism as DiscoverContent's dest_photos (Xcode flattens loose
    // resources to the bundle root, see that loader's doc comment).
    private static let placeholderTripImage: UIImage? = {
        guard let url = Bundle.main.url(forResource: "placeholderTrip", withExtension: "png"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }()
}

/// Port of index.css's `wx-*` keyframes and index.js's `wxAnimClass()` — the
/// weather glyph moves according to what it depicts: sun pulses, clouds
/// drift, rain shakes downward, snow rocks, storms jolt, fog breathes.
///
/// The motion is driven by an explicit `withAnimation` in `onAppear`, never
/// by `.animation(_:value:)`. A `repeatForever` attached as a modifier also
/// animates the view's POSITION when an enclosing ScrollView lays it out, so
/// the icon drifts across the screen instead of in place — the same trap the
/// welcome screen's orb hit.
///
/// Used only for the single large icon on the weather card. The seven small
/// icons in a forecast row stay static on purpose: seven glyphs all moving at
/// once reads as noise, not weather.
struct AnimatedWeatherIcon: View {
    let emoji: String
    let code: Int
    var size: CGFloat

    private enum Motion { case sunny, cloudy, foggy, rainy, snowy, stormy, idle }

    private var motion: Motion {
        switch code {
        case 0, 1: .sunny
        case 2, 3: .cloudy
        case 45, 48: .foggy
        case 51...67, 80...82: .rainy
        case 71...77: .snowy
        case 95...99: .stormy
        default: .idle
        }
    }

    /// Half each web duration, because autoreversing covers the keyframes'
    /// out-and-back in one repeat.
    private var duration: Double {
        switch motion {
        case .sunny: 1.5
        case .cloudy: 2.0
        case .foggy: 1.5
        case .rainy: 1.1
        case .snowy: 1.75
        case .stormy: 0.9
        case .idle: 2.5
        }
    }

    private func scale(_ on: Bool) -> CGFloat {
        guard on else { return 1 }
        switch motion {
        case .sunny: return 1.10
        case .foggy: return 0.95
        case .snowy: return 1.05
        case .stormy: return 1.07
        default: return 1
        }
    }

    private func rotation(_ on: Bool) -> Double {
        switch motion {
        case .rainy: return on ? 4 : -4
        case .snowy: return on ? 12 : -12
        default: return 0
        }
    }

    private func offsetY(_ on: Bool) -> CGFloat {
        guard on else { return 0 }
        switch motion {
        case .cloudy, .idle: return -6
        case .rainy: return 5
        default: return 0
        }
    }

    private func opacity(_ on: Bool) -> Double {
        motion == .foggy && on ? 0.6 : 1
    }

    var body: some View {
        // phaseAnimator, not `withAnimation(.repeatForever)` in onAppear: the
        // weather card rebuilds when its data arrives, which drops a
        // repeating animation started on appear and leaves the glyph frozen
        // at the end of its cycle (confirmed — two screenshots a second apart
        // were pixel-identical). A phase animator keeps cycling across body
        // updates.
        Text(emoji)
            .font(.system(size: size))
            .phaseAnimator([false, true]) { content, on in
                content
                    .scaleEffect(scale(on))
                    .rotationEffect(.degrees(rotation(on)))
                    .offset(y: offsetY(on))
                    .opacity(opacity(on))
            } animation: { _ in .easeInOut(duration: duration) }
    }
}
