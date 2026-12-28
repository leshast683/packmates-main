import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Port of tripPreview.html's mobile layout — tapping a trip's hero card
/// on Home lands here first (not straight into the packing list), same as
/// clicking the dashboard trip card on web goes to tripPreview.html while
/// the bottom-nav "Packing" tab goes straight to packing-list.html.
/// tripPreviewRight (desktop packing-preview sidebar) and the realtime
/// presence/collab bar are intentionally not ported — the sidebar doesn't
/// exist on web's own mobile layout either (`.tripPreviewRight { display:
/// none }`), and presence here would just duplicate what the Packing tab
/// already shows live.
struct TripOverviewView: View {
    let trip: Trip
    @Environment(\.dismiss) private var dismiss

    @State private var members: [TripRepository.TripMember] = []
    @State private var activities: [TripActivity] = []
    @State private var activityImages: [String: String] = [:]
    @State private var brief: DestinationBrief?
    @State private var isLoadingBrief = true
    @State private var weather: DashboardWeatherService.CurrentWeather?
    /// Photo behind the 7-day forecast card, under a navy scrim — the trip
    /// photo is the fallback when Pexels has nothing for the destination.
    @State private var forecastPhotoURL: String?
    @State private var showingAddActivity = false
    @State private var newActivityName = ""
    @State private var newActivityType = activityTypeOptions[0]
    @State private var showingCopiedToast = false
    @State private var showMembersSheet = false
    @State private var language = LanguageManager.shared
    @State private var tempUnit = TempUnitManager.shared

    private let tripRepository = TripRepository()
    private let briefService = DestinationBriefService()
    private let pexels = PexelsService()
    private let dashboardWeatherService = DashboardWeatherService()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                banner
                headerRow
                inviteCard
                itinerarySection
                beforeYouGoSection
                weatherStrip
            }
            // Clears the floating tab bar, which overlays this screen — 40pt
            // left the last card tucked underneath it. Matches HomeView's
            // own bottom inset.
            .padding(.bottom, 88)
        }
        .background(Brand.bg)
        // The banner photo runs to the very top of the screen, behind the
        // status bar, the way DiscoverView's hero does — without this the
        // ScrollView stops at the safe area and the trip opens on a strip of
        // page background above the photo.
        .ignoresSafeArea(edges: .top)
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $showingAddActivity) { addActivitySheet }
    }

    // MARK: Banner

    /// The photo is a .background of a fixed-size container, never a ZStack
    /// sibling. As a sibling, a .scaledToFill() AsyncImage reports its native
    /// pixel width as the stack's ideal width — .clipped() hides the overflow
    /// but the *layout* stays that wide, so the whole screen's content became
    /// wider than the device and every row ended up centred and cut off at
    /// both edges ("Lisbon" rendering as "isbon").
    private var banner: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 280)
            .background {
                if let imageUrl = trip.imageUrl, let url = URL(string: imageUrl) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { Brand.navyDeep }
                    }
                } else {
                    Brand.navyDeep
                }
            }
            .clipped()
            .overlay {
                LinearGradient(
                    colors: [.black.opacity(0.08), .black.opacity(0.1), Brand.navyDeep.opacity(0.75)],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .overlay(alignment: .bottomLeading) { bannerTitle }
            .overlay(alignment: .topLeading) { bannerBackButton }
    }

    private var bannerTitle: some View {
        VStack(alignment: .leading, spacing: 6) {
                Text(trip.destination)
                    .font(.system(size: 34, weight: .heavy, design: .serif))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 2)
                Text(bannerMeta)
                    .font(.montserrat(.medium, size: 13))
                    .foregroundStyle(.white.opacity(0.85))
            }
        .padding(.horizontal, 20).padding(.bottom, 24)
    }

    private var bannerBackButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(.black.opacity(0.3), in: Circle())
        }
        .buttonStyle(.plain)
        // The photo now extends under the status bar, so the back button has
        // to clear it on its own rather than relying on the safe area the
        // ScrollView no longer observes.
        .padding(.leading, 16).padding(.top, 60)
    }

    private var bannerMeta: String {
        var parts: [String] = []
        if let from = trip.fromDate, let to = trip.toDate {
            parts.append("\(HeroCardView.display(from)) – \(HeroCardView.display(to))")
        }
        parts.append(trip.travelers == 1 ? "1 traveler" : "\(trip.travelers) travelers")
        return parts.joined(separator: " • ")
    }

    // MARK: Header row

    /// Full Packing List and Trip Members sit side by side as two equal
    /// boxes. Each child fills the available width and height, and the
    /// .fixedSize on the row collapses that to the taller of the two, so the
    /// boxes match whichever one has more in it.
    private var headerRow: some View {
        HStack(spacing: 12) {
            NavigationLink(value: HomeRoute.packingList(trip.id)) {
                VStack(spacing: 8) {
                    Image(systemName: "bag.fill").font(.system(size: 14)).foregroundStyle(.white)
                    Text(language.tr("tripPreview.fullPackingList"))
                        .font(.montserrat(.bold, size: 13))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(14)
                .background(
                    LinearGradient(colors: [Brand.tealA, Brand.green], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 14)
                )
            }
            .buttonStyle(.plain)

            if !members.isEmpty {
                membersBox
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16)
    }

    /// Tapping the members box opens the roster, where an owner can add a
    /// packmate or remove someone — the two things tripPreview.html could
    /// do and this screen could only show.
    private var membersBox: some View {
        Button { showMembersSheet = true } label: { membersBoxContent }
            .buttonStyle(.plain)
            .sheet(isPresented: $showMembersSheet) {
                TripMembersSheet(trip: trip) {
                    Task { await load() }
                    NotificationCenter.default.post(name: .tripsDidChange, object: nil)
                }
            }
    }

    private var membersBoxContent: some View {
        VStack(spacing: 8) {
            Text(language.tr("tripPreview.tripMembers").uppercased())
                .font(.montserrat(.heavy, size: 10)).tracking(1).foregroundStyle(Brand.textTertiary)
                .multilineTextAlignment(.center)
            HStack(spacing: -8) {
                ForEach(members, id: \.userId) { member in
                    Text(HomeView.initials(member.name ?? "?"))
                        .font(.montserrat(.bold, size: 13)).foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Self.avatarColor(for: member.userId.uuidString), in: Circle())
                        .overlay(Circle().stroke(Brand.surface, lineWidth: 2))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(14)
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1.5))
    }

    /// Every member used to be the same teal, so a group of packmates read as
    /// one repeated blob. Colours come from the brand palette and are picked
    /// by hashing the member's id, not their position in the array — the same
    /// person keeps the same colour however the list is ordered or filtered,
    /// which is the same reason TravelerCovers hashes an identity.
    private static let avatarPalette: [Color] = [
        Brand.green,                 // signature green
        Brand.navy,                  // navy blue
        Color(hex: "7fa968"),        // sage green
        Brand.tealA,                 // teal
        Brand.navyMid,               // lighter navy
        Color(hex: "4d8225"),        // deep green
    ]

    private static func avatarColor(for key: String) -> Color {
        var hash: UInt32 = 5381
        for unit in key.utf16 { hash = (hash &* 33) ^ UInt32(unit) }
        return avatarPalette[Int(hash % UInt32(avatarPalette.count))]
    }

    // MARK: Invite card

    private var inviteCard: some View {
        Group {
            if let inviteCode = trip.inviteCode {
                HStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "person.2.fill").font(.system(size: 14)).foregroundStyle(Brand.green)
                            .frame(width: 36, height: 36).background(Brand.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr("tripPreview.invitePackmates")).font(.montserrat(.semibold, size: 11)).foregroundStyle(Brand.textTertiary)
                            Text(inviteCode).font(.montserrat(.bold, size: 14)).foregroundStyle(Brand.textPrimary)
                        }
                    }
                    Spacer()
                    Button {
                        InviteClipboard.copy(shareURL(inviteCode: inviteCode))
                        showingCopiedToast = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            showingCopiedToast = false
                        }
                    } label: {
                        Text(showingCopiedToast ? language.tr("tripPreview.copied") : language.tr("tripPreview.copyLink"))
                            .font(.montserrat(.bold, size: 11.5)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Brand.tealA, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1.5))
                .padding(.horizontal, 16)
            }
        }
    }

    private func shareURL(inviteCode: String) -> String {
        "https://packmatesai.com/joinTrip.html?code=\(inviteCode.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? inviteCode)"
    }

    // MARK: Itinerary

    private var itinerarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(language.tr("tripPreview.tripItinerary").uppercased()).font(.montserrat(.heavy, size: 10)).tracking(1.2).foregroundStyle(Brand.textTertiary)
                Rectangle().fill(Brand.border).frame(height: 1)
            }

            VStack(spacing: 0) {
                ForEach(Array(activities.enumerated()), id: \.offset) { index, activity in
                    itineraryRow(activity, isLast: index == activities.count - 1)
                }
            }

            Button { showingAddActivity = true } label: {
                Text(language.tr("tripPreview.addActivity")).font(.montserrat(.bold, size: 12)).foregroundStyle(Brand.tealA)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    private func itineraryRow(_ activity: TripActivity, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 4) {
                Circle().fill(Color(hex: "2d3a45")).frame(width: 10, height: 10)
                if !isLast {
                    Rectangle().fill(Brand.border).frame(width: 1.5).frame(maxHeight: .infinity)
                }
            }
            .frame(width: 28)
            .padding(.top, 6)

            HStack(spacing: 12) {
                Group {
                    if let urlString = activityImages[activity.name], let url = URL(string: urlString) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image { image.resizable().scaledToFill() } else { Brand.border }
                        }
                    } else {
                        Brand.border
                    }
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 4) {
                    Text(activity.name).font(.montserrat(.semibold, size: 13.5)).foregroundStyle(Brand.textPrimary)
                    HStack(spacing: 5) {
                        Image(systemName: "mappin.and.ellipse").font(.system(size: 10)).foregroundStyle(Brand.textTertiary)
                        Text(Self.typeLabelKey(for: activity.type).map { language.tr($0) } ?? activity.type).font(.montserrat(size: 11)).foregroundStyle(Brand.textTertiary)
                    }
                }
                Spacer()
            }
            .padding(10)
            .background(Brand.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Brand.border, lineWidth: 1))
            .padding(.bottom, 10)
        }
    }

    // MARK: Add Activity sheet

    private var addActivitySheet: some View {
        NavigationStack {
            Form {
                Section(language.tr("tripPreview.activityName")) {
                    TextField(language.tr("tripPreview.activityNamePlaceholder"), text: $newActivityName)
                }
                Section(language.tr("tripPreview.type")) {
                    Picker(language.tr("tripPreview.type"), selection: $newActivityType) {
                        ForEach(Self.activityTypeOptions, id: \.label) { option in
                            Text(language.tr(option.labelKey)).tag(option)
                        }
                    }
                    .pickerStyle(.navigationLink)
                }
            }
            .navigationTitle(language.tr("tripPreview.addActivityModalTitle"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("profile.deleteModal.cancel")) { showingAddActivity = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.tr("tripPreview.add")) { addActivity() }
                        .disabled(newActivityName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func addActivity() {
        let name = newActivityName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        activities.append(TripActivity(name: name, type: newActivityType.label))
        newActivityName = ""
        showingAddActivity = false
        Task {
            // RLS only allows the trip's actual owner to write it - a
            // member's save attempt below just fails silently (same net
            // effect as not persisting at all), which is fine since the
            // activity is still shown locally for the rest of this session.
            if let userId = try? await supabase.auth.session.user.id {
                var updatedTrip = trip
                updatedTrip.activities = activities
                try? await tripRepository.saveTrip(updatedTrip, ownerId: userId)
            }
            await loadActivityImage(for: name)
        }
    }

    // MARK: Before You Go

    private var beforeYouGoSection: some View {
        Group {
            if let brief {
                // Port of tripPreview.html's .byg-card: the teal world-map
                // artwork behind the whole card, with four frosted-glass
                // tiles over it (web: rgba(255,255,255,0.25) + a white
                // border + backdrop-filter). The tiles used to be opaque
                // pastel chips, one tint each, which left no way for a
                // background to show through at all.
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Text("✦").foregroundStyle(Brand.green)
                        Text(language.tr("tripPreview.beforeYouGo")).font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary)
                        Text("AI").font(.montserrat(.bold, size: 8)).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Brand.green, in: Capsule())
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        briefTile(icon: "byg_visa", label: language.tr("discover.brief.visa"), text: brief.visa)
                        briefTile(icon: "byg_currency", label: language.tr("discover.brief.currency"), text: brief.currency)
                        briefTile(icon: "byg_weather", label: language.tr("discover.brief.weather"), text: brief.weather)
                        briefTile(icon: "byg_safety", label: language.tr("discover.brief.safety"), text: brief.safety)
                    }
                }
                .padding(14)
                .background {
                    // .background, not a ZStack sibling — a .scaledToFill()
                    // image as a sibling would size the card to the artwork.
                    Color.white
                    Image("byg_bg").resizable().scaledToFill()
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: "e8edf1"), lineWidth: 1.5))
                .padding(.horizontal, 16)
            } else if isLoadingBrief {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
    }

    private func briefTile(icon: String, label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            if let uiImage = Self.bundledImage(icon) {
                Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 36, height: 36)
            }
            Text(label.uppercased()).font(.montserrat(.heavy, size: 9)).tracking(0.8).foregroundStyle(Color(hex: "1a2a35"))
            Text(text).font(.montserrat(size: 10.5)).foregroundStyle(Color(hex: "4b5a66")).lineLimit(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        // Glass, not a tint: white at low opacity so the map artwork behind
        // the card reads through every tile, with the bright white hairline
        // that gives it the edge-lit look.
        .background(.white.opacity(0.28), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.7), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
    }

    // MARK: Weather strip

    private var weatherStrip: some View {
        Group {
            if let weather, !weather.days.isEmpty {
                // Port of tripPreview.html's .trip-weather-strip: one dark
                // navy card, a green uppercase header with a calendar glyph,
                // and seven equal columns separated by hairlines. The web
                // deliberately fits all seven on screen rather than scrolling
                // ("no horizontal scroll, so every day is visible without a
                // swipe gesture that has no visual cue"), so this is a fixed
                // 7-column grid, not the horizontal ScrollView it was.
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Brand.green2)
                        Text(language.tr("tripPreview.sevenDayForecast").uppercased())
                            .font(.montserrat(.heavy, size: 10)).tracking(1.5)
                            .foregroundStyle(Brand.green2)
                        Spacer()
                    }
                    .padding(.horizontal, 16).padding(.top, 18)

                    HStack(alignment: .top, spacing: 0) {
                        ForEach(Array(weather.days.prefix(7).enumerated()), id: \.offset) { index, day in
                            forecastColumn(day)
                                .frame(maxWidth: .infinity)
                                .overlay(alignment: .trailing) {
                                    if index < min(weather.days.count, 7) - 1 {
                                        Rectangle().fill(.white.opacity(0.09)).frame(width: 1)
                                    }
                                }
                        }
                    }
                    .padding(.top, 10).padding(.bottom, 32)
                }
                .frame(maxWidth: .infinity)
                .background {
                    // Destination photo under a navy scrim, matching the web's
                    // .trip-weather-strip background-image + .wx-overlay. The
                    // gradient underneath is what shows while the photo loads
                    // or if there isn't one. .background, so a scaledToFill
                    // photo can't widen the card — the same leak the banner
                    // above hit.
                    LinearGradient(colors: [Color(hex: "0b1f32"), Color(hex: "0d2a42")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    if let forecastPhotoURL, let url = URL(string: forecastPhotoURL) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image { image.resizable().scaledToFill() }
                        }
                    }
                    // Lighter and more transparent than the web's .wx-overlay
                    // (.62/.84) so the destination photo stays visible. The
                    // hue is a deliberately saturated navy blue rather than a
                    // near-black one: at this opacity a desaturated tint just
                    // reads as grey over a grey photo, and the tint has to
                    // still look navy.
                    LinearGradient(
                        colors: [Color(hex: "123a6b").opacity(0.46), Color(hex: "0c2749").opacity(0.66)],
                        startPoint: .topLeading, endPoint: .bottom
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
                .padding(.horizontal, 16)
            }
        }
    }

    /// One .weather-col: weekday, date, icon, high, low, chance of rain.
    /// Sized from the web's own max-width:640px rule, which is the layout
    /// that actually applies on a phone.
    private func forecastColumn(_ day: DashboardWeatherService.ForecastDay) -> some View {
        VStack(spacing: 0) {
            Text(day.label.uppercased())
                .font(.montserrat(.heavy, size: 10)).tracking(0.5)
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(day.dateLabel)
                .font(.montserrat(size: 8.5))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 2)
            Text(day.icon)
                .font(.system(size: 22))
                .padding(.top, 5)
            Text(tempUnit.formatTemp(day.hi, withUnit: false))
                .font(.montserrat(.bold, size: 15))
                .foregroundStyle(.white)
                .padding(.top, 5)
            if let lo = day.lo {
                Text(tempUnit.formatTemp(lo, withUnit: false))
                    .font(.montserrat(.medium, size: 10))
                    .foregroundStyle(Color(hex: "8cc3f0").opacity(0.65))
                    .padding(.top, 2)
            }
            if let precip = day.precipChance {
                HStack(spacing: 2) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 7))
                        .foregroundStyle(Color(hex: "64b4ff").opacity(0.75))
                    Text("\(precip)%")
                        .font(.montserrat(size: 8.5))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 10)
    }

    // MARK: Load

    private func load() async {
        async let fetchedMembers = (try? await tripRepository.fetchTripMembers(tripId: trip.id)) ?? []
        async let fetchedBrief = briefService.brief(
            destination: trip.destination,
            country: trip.destinationCountry ?? trip.destination,
            dates: (trip.fromDate.flatMap { from in trip.toDate.map { "\(from) to \($0)" } })
        )
        async let fetchedWeather = dashboardWeatherService.weather(for: trip.destination, language: trip.destinationLang)
        // Same query tripPreview.html uses for the forecast strip's photo.
        // Excludes the banner photo so the two shots of the same destination
        // on this screen are never the same image.
        async let fetchedForecastPhoto = pexels.photoURL(
            for: "\(trip.destination) city landscape",
            excluding: trip.imageUrl
        )

        // Warm the packing state for this trip while the overview renders,
        // so "Full Packing List" opens on content instead of a spinner.
        // Fire-and-forget: nothing here waits on it, and it only populates
        // PackingStateRepository.cached.
        Task {
            if let userId = try? await supabase.auth.session.user.id {
                _ = try? await PackingStateRepository().fetch(tripId: trip.id, userId: userId)
            }
        }

        members = await fetchedMembers
        activities = trip.activities.isEmpty ? Self.defaultActivities(for: trip.destination) : trip.activities
        brief = await fetchedBrief
        isLoadingBrief = false
        weather = await fetchedWeather
        // No fallback to trip.imageUrl — that's the banner photo, and reusing
        // it here is the exact thing the exclusion above exists to prevent.
        // With no photo the card keeps its navy gradient, which is fine.
        forecastPhotoURL = await fetchedForecastPhoto

        for activity in activities {
            await loadActivityImage(for: activity.name)
        }
    }

    private func loadActivityImage(for activityName: String) async {
        guard activityImages[activityName] == nil else { return }
        if let url = await pexels.photoURL(for: "\(activityName) \(trip.destination)") {
            activityImages[activityName] = url
        } else if let imageUrl = trip.imageUrl {
            activityImages[activityName] = imageUrl
        }
    }

    private static var imageCache: [String: UIImage] = [:]

    private static func bundledImage(_ name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        imageCache[name] = image
        return image
    }

    // MARK: Default activities / activity types

    struct ActivityTypeOption: Hashable {
        let label: String
        let labelKey: String
        let icon: String
    }

    static let activityTypeOptions: [ActivityTypeOption] = [
        .init(label: "Sightseeing", labelKey: "tripPreview.activity.sightseeing", icon: "activity_sightseeing"),
        .init(label: "Dining", labelKey: "tripPreview.activity.dining", icon: "activity_dining"),
        .init(label: "Beach", labelKey: "tripPreview.activity.beach", icon: "activity_beach"),
        .init(label: "Hiking", labelKey: "tripPreview.activity.hiking", icon: "activity_hiking"),
        .init(label: "Camping", labelKey: "tripPreview.activity.camping", icon: "activity_camping"),
        .init(label: "Gym", labelKey: "tripPreview.activity.gym", icon: "activity_gym"),
        .init(label: "Swimming", labelKey: "tripPreview.activity.swimming", icon: "activity_swimming"),
        .init(label: "Snow Sports", labelKey: "tripPreview.activity.snowSports", icon: "activity_snowsports"),
        .init(label: "Business Trip", labelKey: "tripPreview.activity.businessTrip", icon: "activity_business"),
        .init(label: "Night Out", labelKey: "tripPreview.activity.nightOut", icon: "activity_nightout"),
        .init(label: "Baby", labelKey: "tripPreview.activity.baby", icon: "activity_baby"),
        .init(label: "Theme Park", labelKey: "tripPreview.activity.themePark", icon: "activity_themepark"),
        .init(label: "Festival", labelKey: "tripPreview.activity.festival", icon: "activity_festival"),
        .init(label: "Road Trip", labelKey: "tripPreview.activity.roadTrip", icon: "activity_roadtrip"),
    ]

    /// Display-only lookup — `activity.type` itself stays the canonical
    /// English label for storage (matches `defaultActivities`'s "Sightseeing"/
    /// "Dining" strings), only the rendered text is translated.
    private static func typeLabelKey(for type: String) -> String? {
        activityTypeOptions.first { $0.label == type }?.labelKey
    }

    /// Port of tripPreview.html's CITY_DEFAULTS/getDefaultActivities() —
    /// verbatim landmark list per city, falling back to three generic
    /// Sightseeing/Dining stops for an unlisted destination.
    private static let cityDefaults: [String: [String]] = [
        "amsterdam": ["Rijksmuseum", "Anne Frank House", "Canal Ring"],
        "paris": ["Eiffel Tower", "Louvre Museum", "Notre Dame"],
        "new york": ["Central Park", "Times Square", "Brooklyn Bridge"],
        "nyc": ["Central Park", "Times Square", "Brooklyn Bridge"],
        "london": ["Big Ben", "Tower of London", "Buckingham Palace"],
        "rome": ["Colosseum", "Vatican City", "Trevi Fountain"],
        "barcelona": ["Sagrada Familia", "Park Güell", "Las Ramblas"],
        "tokyo": ["Shibuya Crossing", "Senso-ji Temple", "Shinjuku"],
        "dubai": ["Burj Khalifa", "Dubai Mall", "Palm Jumeirah"],
        "sydney": ["Sydney Opera House", "Harbour Bridge", "Bondi Beach"],
        "istanbul": ["Hagia Sophia", "Grand Bazaar", "Topkapi Palace"],
        "prague": ["Charles Bridge", "Old Town Square", "Prague Castle"],
        "vienna": ["Schönbrunn Palace", "St. Stephen's Cathedral", "Belvedere"],
        "berlin": ["Brandenburg Gate", "Reichstag", "Berlin Wall Memorial"],
        "madrid": ["Prado Museum", "Royal Palace", "Retiro Park"],
        "lisbon": ["Belem Tower", "Alfama District", "Jerónimos Monastery"],
        "athens": ["Acropolis", "Parthenon", "Ancient Agora"],
        "bangkok": ["Grand Palace", "Wat Pho", "Chatuchak Market"],
        "singapore": ["Marina Bay Sands", "Gardens by the Bay", "Sentosa Island"],
        "miami": ["South Beach", "Art Deco District", "Wynwood Walls"],
        "los angeles": ["Hollywood Sign", "Santa Monica Pier", "Griffith Observatory"],
        "chicago": ["Millennium Park", "Navy Pier", "Art Institute of Chicago"],
        "san francisco": ["Golden Gate Bridge", "Alcatraz Island", "Fisherman's Wharf"],
        "las vegas": ["Las Vegas Strip", "Fremont Street", "Bellagio Fountains"],
        "bali": ["Ubud Monkey Forest", "Tanah Lot Temple", "Kuta Beach"],
        "cancun": ["Chichen Itza", "Tulum Ruins", "Isla Mujeres"],
        "hawaii": ["Waikiki Beach", "Diamond Head", "Pearl Harbor"],
        "rio": ["Christ the Redeemer", "Copacabana Beach", "Sugarloaf Mountain"],
        "cairo": ["Pyramids of Giza", "Egyptian Museum", "Khan el-Khalili"],
        "marrakech": ["Medina", "Jemaa el-Fna", "Majorelle Garden"],
        "moscow": ["Red Square", "Kremlin", "St. Basil's Cathedral"],
        "beijing": ["Great Wall of China", "Forbidden City", "Tiananmen Square"],
        "hong kong": ["Victoria Peak", "Temple Street Night Market", "Star Ferry"],
        "seoul": ["Gyeongbokgung Palace", "Myeongdong", "N Seoul Tower"],
        "toronto": ["CN Tower", "Niagara Falls", "Distillery District"],
        "mexico city": ["Teotihuacan", "Frida Kahlo Museum", "Zocalo"],
        "buenos aires": ["Recoleta Cemetery", "La Boca", "Plaza de Mayo"],
        "cape town": ["Table Mountain", "Robben Island", "Boulders Beach"],
        "munich": ["Marienplatz", "Neuschwanstein Castle", "English Garden"],
        "florence": ["Uffizi Gallery", "Florence Cathedral", "Ponte Vecchio"],
        "venice": ["St. Mark's Basilica", "Grand Canal", "Rialto Bridge"],
        "maldives": ["Baa Atoll", "Male City", "Snorkeling Reef"],
        "santorini": ["Oia Sunset", "Fira Town", "Red Beach"],
        "budapest": ["Parliament Building", "Buda Castle", "Széchenyi Baths"],
        "stockholm": ["Vasa Museum", "Gamla Stan", "ABBA Museum"],
        "copenhagen": ["Nyhavn", "Tivoli Gardens", "The Little Mermaid"],
        "oslo": ["Viking Ship Museum", "Vigeland Park", "Akershus Fortress"],
        "zurich": ["Zurich Old Town", "Lake Zurich", "Grossmünster"],
        "dubrovnik": ["Old Town Walls", "Lokrum Island", "Stradun"],
    ]

    static func defaultActivities(for destination: String) -> [TripActivity] {
        let d = destination.lowercased()
        if let match = cityDefaults.first(where: { d.contains($0.key) || $0.key.contains(d) }) {
            return match.value.map { TripActivity(name: $0, type: "Sightseeing") }
        }
        let lang = LanguageManager.shared
        return [
            TripActivity(name: lang.tr("tripPreview.defaultActivity.cityCenter", ["destination": destination]), type: "Sightseeing"),
            TripActivity(name: lang.tr("tripPreview.defaultActivity.oldTown", ["destination": destination]), type: "Sightseeing"),
            TripActivity(name: lang.tr("tripPreview.defaultActivity.localMarket", ["destination": destination]), type: "Dining"),
        ]
    }
}

/// Copies a trip invite link with an expiry.
///
/// The link is a bearer capability: anyone holding it can join the trip.
/// A plain `UIPasteboard.general.string` leaves it on the clipboard
/// indefinitely and, with Universal Clipboard, on every other device
/// signed into the same Apple account. Ten minutes is long enough to
/// paste it into a message and short enough that it isn't still sitting
/// there days later.
enum InviteClipboard {
    static func copy(_ link: String) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: link]],
            options: [.expirationDate: Date().addingTimeInterval(10 * 60)]
        )
    }
}
