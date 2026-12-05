import SwiftUI
import UIKit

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
    @State private var showingAddActivity = false
    @State private var newActivityName = ""
    @State private var newActivityType = activityTypeOptions[0]
    @State private var showingCopiedToast = false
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
                membersCard
                itinerarySection
                beforeYouGoSection
                weatherStrip
            }
            .padding(.bottom, 40)
        }
        .background(Brand.bg)
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $showingAddActivity) { addActivitySheet }
    }

    // MARK: Banner

    private var banner: some View {
        ZStack(alignment: .bottomLeading) {
            if let imageUrl = trip.imageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Brand.navyDeep }
                }
            } else {
                Brand.navyDeep
            }
            LinearGradient(
                colors: [.black.opacity(0.08), .black.opacity(0.1), Brand.navyDeep.opacity(0.75)],
                startPoint: .top, endPoint: .bottom
            )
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

            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.black.opacity(0.3), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 16).padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(height: 230)
        .clipped()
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

    private var headerRow: some View {
        HStack {
            NavigationLink {
                PackingListView(trip: trip)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "bag.fill").font(.system(size: 12))
                    Text(language.tr("tripPreview.fullPackingList")).font(.montserrat(.bold, size: 13))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(
                    LinearGradient(colors: [Brand.tealA, Brand.green], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 10)
                )
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.horizontal, 16)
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
                        UIPasteboard.general.string = shareURL(inviteCode: inviteCode)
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

    // MARK: Members card

    private var membersCard: some View {
        Group {
            if !members.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(language.tr("tripPreview.tripMembers").uppercased()).font(.montserrat(.heavy, size: 10)).tracking(1).foregroundStyle(Brand.textTertiary)
                    HStack(spacing: -8) {
                        ForEach(members, id: \.userId) { member in
                            Text((member.name ?? "?").prefix(1).uppercased())
                                .font(.montserrat(.bold, size: 13)).foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(Brand.tealA, in: Circle())
                                .overlay(Circle().stroke(Brand.surface, lineWidth: 2))
                        }
                    }
                }
                .padding(14)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Brand.border, lineWidth: 1.5))
                .padding(.horizontal, 16)
            }
        }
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
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Text("✦").foregroundStyle(Brand.green)
                        Text(language.tr("tripPreview.beforeYouGo")).font(.montserrat(.bold, size: 13)).foregroundStyle(Brand.textPrimary)
                        Text("AI").font(.montserrat(.bold, size: 8)).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Brand.green, in: Capsule())
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        briefTile(icon: "byg_visa", tint: Color(hex: "7857d2"), label: language.tr("discover.brief.visa"), text: brief.visa)
                        briefTile(icon: "byg_currency", tint: Color(hex: "00a064"), label: language.tr("discover.brief.currency"), text: brief.currency)
                        briefTile(icon: "byg_weather", tint: Color(hex: "d97706"), label: language.tr("discover.brief.weather"), text: brief.weather)
                        briefTile(icon: "byg_safety", tint: Color(hex: "dc3545"), label: language.tr("discover.brief.safety"), text: brief.safety)
                    }
                }
                .padding(.horizontal, 16)
            } else if isLoadingBrief {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
    }

    private func briefTile(icon: String, tint: Color, label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            if let uiImage = Self.bundledImage(icon) {
                Image(uiImage: uiImage).resizable().scaledToFit().frame(width: 32, height: 32)
            }
            Text(label.uppercased()).font(.montserrat(.heavy, size: 9)).tracking(0.8).foregroundStyle(Brand.textPrimary)
            Text(text).font(.montserrat(size: 10.5)).foregroundStyle(Brand.textSecondary).lineLimit(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(tint.opacity(0.18), lineWidth: 1))
    }

    // MARK: Weather strip

    private var weatherStrip: some View {
        Group {
            if let weather, !weather.days.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(language.tr("tripPreview.sevenDayForecast").uppercased()).font(.montserrat(.heavy, size: 10)).tracking(1).foregroundStyle(Brand.textTertiary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(weather.days.prefix(7), id: \.label) { day in
                                VStack(spacing: 4) {
                                    Text(day.label).font(.montserrat(size: 10)).foregroundStyle(Brand.textTertiary)
                                    Text(day.icon).font(.system(size: 18))
                                    Text(tempUnit.formatTemp(day.hi, withUnit: false)).font(.montserrat(.semibold, size: 12)).foregroundStyle(Brand.textPrimary)
                                }
                                .frame(width: 58)
                                .padding(.vertical, 8)
                                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.border, lineWidth: 1))
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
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

        members = await fetchedMembers
        activities = trip.activities.isEmpty ? Self.defaultActivities(for: trip.destination) : trip.activities
        brief = await fetchedBrief
        isLoadingBrief = false
        weather = await fetchedWeather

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
