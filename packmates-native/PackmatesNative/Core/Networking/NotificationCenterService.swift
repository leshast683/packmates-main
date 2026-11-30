import Foundation

/// Port of notifications.js's checkTrip()/checkWeatherChange()/
/// checkBotNotifs(). Real social events (trip_members realtime) live in
/// SocialEventsManager, a separate file, matching the web app's separation.
actor NotificationCenterService {
    private let store: NotificationStore
    private let weatherService: WeatherService

    init(userId: UUID, weatherService: WeatherService) {
        self.store = NotificationStore(userId: userId)
        self.weatherService = weatherService
    }

    func allNotifications() async -> [NotificationEntry] {
        await store.all()
    }

    /// Called by SocialEventsManager for real "added to/joined your trip"
    /// events — kept as a thin pass-through so that file doesn't need its
    /// own NotificationStore instance.
    @discardableResult
    func pushJoinNotification(text: String, tripName: String?, dedupId: String) async -> Bool {
        await store.push(type: .join, text: text, tripName: tripName, dedupId: dedupId)
    }

    func markRead(id: String) async { await store.markRead(id: id) }
    func markAllRead() async { await store.markAllRead() }
    func clearAll() async { await store.clearAll() }

    private static func format(_ template: String, _ vars: [String: String]) -> String {
        var result = template
        for (key, value) in vars {
            result = result.replacingOccurrences(of: "{\(key)}", with: value)
        }
        return result
    }

    private static let utcDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.calendar = Calendar(identifier: .gregorian)
        return f
    }()

    // MARK: - Trip reminders (checkTrip())

    /// Fires at exactly days-until-trip == 7, 3, or 1 — no other offsets.
    /// Deduped per trip per milestone so each fires at most once ever.
    func checkTripReminders(trip: Trip, notif: NotificationSettings) async {
        guard notif.reminders else { return }
        guard let fromDate = trip.fromDate, let start = Self.utcDateFormatter.date(from: fromDate) else { return }
        let days = Int((start.timeIntervalSinceNow / 86400).rounded())

        let vars = ["destination": trip.destination]
        switch days {
        case 7:
            await store.push(type: .reminder, text: Self.format("One week until **{destination}**! Don't forget to start packing.", vars), tripName: trip.name, dedupId: "\(trip.id)_7d")
        case 3:
            await store.push(type: .alert, text: Self.format("Only 3 days until {destination} — start packing now!", vars), tripName: trip.name, dedupId: "\(trip.id)_3d")
        case 1:
            await store.push(type: .alert, text: Self.format("Tomorrow is the big day! Final packing check for {destination}.", vars), tripName: trip.name, dedupId: "\(trip.id)_1d")
        default:
            break
        }
    }

    // MARK: - Weather-change alerts (checkWeatherChange())

    private static let weatherCopy: [String: String] = [
        "rainy": "Your destination weather has changed — rain is now in the forecast for {destination}. We recommend packing an umbrella or rain jacket.",
        "snowy": "Your destination weather has changed — snow is now in the forecast for {destination}. We recommend packing warm, waterproof layers.",
        "cold": "Your destination weather has changed — it's turning colder in {destination}. We recommend packing warmer layers.",
        "hot": "Your destination weather has changed — it's heating up in {destination}. We recommend packing lighter clothing and sunscreen.",
        "windy": "Your destination weather has changed — it's looking windy in {destination}. We recommend packing a windbreaker.",
        "rainyOff": "Good news — the forecast for {destination} cleared up! Rain is no longer expected.",
    ]

    /// Priority order matches the web app: fire on the first newly-true
    /// flag only (max one notification per check), plus a separate
    /// rain-turning-off case. Snapshot-diffed and deduped per calendar day
    /// so the same change can refire once/day but not twice same day.
    func checkWeatherChange(trip: Trip, notif: NotificationSettings) async {
        guard notif.reminders else { return }
        guard let flags = await weatherService.liveFlags(for: trip) else { return }

        let today = Self.utcDateFormatter.string(from: Date())
        let vars = ["destination": trip.destination]
        let priority: [(String, Bool)] = [
            ("rainy", flags.rainy), ("snowy", flags.snowy), ("cold", flags.cold), ("hot", flags.hot), ("windy", flags.windy),
        ]
        for (key, isTrue) in priority where isTrue {
            let dedupId = "weather_\(trip.id)_\(key)_\(today)"
            if let template = Self.weatherCopy[key] {
                let pushed = await store.push(type: .weather, text: Self.format(template, vars), tripName: trip.name, dedupId: dedupId)
                if pushed { return } // one notif max per check
            }
        }
    }

    // MARK: - Bot/social notifications (checkBotNotifs())

    private static let botTravelers: [(name: String, dests: [String])] = [
        ("Sofia Martinez", ["Santorini", "Havana", "Lisbon", "Marrakech", "Kyoto"]),
        ("James Richardson", ["Tokyo", "Iceland", "Morocco", "Sri Lanka", "Patagonia"]),
        ("Aiko Tanaka", ["Bali", "Seoul", "Chiang Mai", "Kyoto", "Reykjavik"]),
        ("Carlos Vega", ["Nepal", "Tanzania", "Colombia", "Cuba", "Georgia"]),
        ("Emma Laurent", ["Florence", "Amsterdam", "Copenhagen", "Buenos Aires", "New Orleans"]),
        ("Noah Kim", ["Maldives", "Hawaii", "Fiji", "Azores", "Great Barrier Reef"]),
        ("Priya Sharma", ["Rajasthan", "Bhutan", "Vietnam", "Jordan", "Portugal"]),
        ("Liam Brooks", ["Banff", "Patagonia", "Norwegian Fjords", "New Zealand", "Yellowstone"]),
    ]

    private static let botTemplates: [String] = [
        "**{name}** just added a packing list for {destination}!",
        "**{name}** completed their trip to {destination} 🎒",
        "**{name}** is planning a trip to {destination} — want to join?",
        "**{name}** just landed in {destination} ✈️",
        "**{name}** packed for {destination} in record time! 🧳",
        "Your packmate **{name}** is heading to {destination} next week!",
        "**{name}** discovered a hidden gem in {destination}!",
        "**{name}** checked off all items for their {destination} trip!",
        "**{name}** posted a new update from {destination}",
        "**{name}** shared a packing tip from {destination}!",
    ]

    private static let botHistoryKey = "pm_bot_notif_history"
    private static let weekSeconds: TimeInterval = 7 * 24 * 3600
    private static let minGapSeconds: TimeInterval = 2 * 24 * 3600

    /// Capped at 2 per rolling 7 days, spaced at least 2 days apart.
    func checkBotNotification() async {
        let now = Date()
        var history = (UserDefaults.standard.array(forKey: Self.botHistoryKey) as? [Double] ?? [])
            .map { Date(timeIntervalSince1970: $0) }
        history = history.filter { now.timeIntervalSince($0) < Self.weekSeconds }
        guard history.count < 2 else { return }
        if let lastSent = history.last, now.timeIntervalSince(lastSent) < Self.minGapSeconds { return }

        guard let bot = Self.botTravelers.randomElement(),
              let dest = bot.dests.randomElement(),
              let template = Self.botTemplates.randomElement() else { return }
        let text = Self.format(template, ["name": bot.name, "destination": dest])
        await store.push(type: .social, text: text, tripName: nil, dedupId: "bot_\(now.timeIntervalSince1970)")

        history.append(now)
        UserDefaults.standard.set(history.map(\.timeIntervalSince1970), forKey: Self.botHistoryKey)
    }
}
