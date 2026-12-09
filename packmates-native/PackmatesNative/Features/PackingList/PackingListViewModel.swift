import Foundation
import Supabase

@MainActor
@Observable
final class PackingListViewModel {
    struct DisplayItem: Identifiable {
        let key: String
        let category: PackingCategory
        let name: String
        var packed: Bool
        var qty: Int
        var isCustom: Bool
        /// Short "why" from an AI hint — either why this quantity was
        /// adjusted or why this destination needs this item. Model output:
        /// already server-sanitised, still rendered as plain text only.
        var reason: String?
        /// PACKING_ICONS key for an AI-added item, which has no ItemDatabase
        /// entry and so can't be resolved through PackingIconNames.lookup.
        var aiIcon: String?
        var id: String { key }
    }

    let trip: Trip
    private(set) var itemsByCategory: [(category: PackingCategory, items: [DisplayItem])] = []
    private(set) var packedCount = 0
    private(set) var totalCount = 0
    var isLoading = true
    var errorMessage: String?
    var newCustomItemName = ""
    var newCustomItemCategory: PackingCategory = .clothing
    private(set) var isFinished = false

    private var itemState: [String: ItemState] = [:]
    private var dismissed: Set<String> = []
    private var customItems: [String: [String]] = [:]
    private var userId: UUID?
    /// Drives the "Adapted for your trip" badge row — set each time
    /// rebuildList() runs (weather can change via the live override).
    private(set) var profile = TripProfile()
    private(set) var userGender: Gender = ""
    /// Defaults to the viewer's own gender (solo trip) and upgrades to
    /// PackingListEngine.sharedListGender once real trip membership (not
    /// just realtime presence) confirms someone else is actually on this
    /// trip — mirrors web's mutable `listGender` in packing-list.js.
    /// Names of the other real trip members, regardless of who is online.
    private(set) var tripMateNames: [String] = []
    /// Drives the collab bar's refresh button spinner.
    private(set) var isSyncingShared = false
    private var listGender: Gender = ""

    /* ── AI hints ─────────────────────────────────────────────────────
       Quantity adjustments and destination-specific items from
       /api/packing-hints, stored once per trip and read by every member so
       a shared trip can't show two people different numbers.

       nil is a perfectly good steady state: no refinement, a failed fetch
       and an offline client all render the deterministic list unchanged.
       Nothing here is ever required for the list to be correct. */
    private let hintsService = PackingHintsService()
    private(set) var aiHints: PackingHintsService.Hints?
    /// Hints were generated before the trip was edited — still shown, but
    /// the button offers a refresh.
    private(set) var aiHintsStale = false
    private var didTryRefine = false

    private let packingStateRepository = PackingStateRepository()
    private let tripRepository = TripRepository()
    private let weatherService = WeatherService()
    let collab = RealtimeCollabManager()

    /// Every suggested item used to default to qty 1 no matter how many
    /// travelers were on the trip — a 2-traveler, 5-day trip still
    /// showed "1" on everything until someone manually bumped each one.
    /// Defaulting to the traveler count is a reasonable one-per-person
    /// guess for a shared packing list; it's still just a default, and
    /// the +/- steppers adjust it same as before. Items flagged
    /// `shared: true` in ItemDatabase (a first aid kit, a tripod, baby
    /// gear, etc.) are the opposite case - communal group gear nobody
    /// expects one-per-person - so they stay at 1 regardless of
    /// travelers, matching web's defaultQty(item).
    /// Port of web's defaultQtyFor(): quantity scales with BOTH traveler
    /// count and trip length. Daily wear is capped at a week because past
    /// that you're doing laundry, not packing 14 shirts.
    private static let qtyDailyCap = 7
    private static let qtyFewCap = 4

    /// A 4-night trip still needs 5 days of clothing.
    private var tripDays: Int {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        guard let fromStr = trip.fromDate, let toStr = trip.toDate,
              let from = f.date(from: fromStr), let to = f.date(from: toStr) else { return 1 }
        let nights = Int((to.timeIntervalSince(from) / 86400).rounded())
        return max(1, min(60, nights + 1))
    }

    /// The deterministic default, overridden by an AI quantity hint when one
    /// exists for this exact item. Mirrors web's hintedQtyFor(): the formula
    /// below stays the floor, so no hints / a failed refine / an offline
    /// client all land on exactly the same number as before the feature.
    ///
    /// Only ever decides the DEFAULT. The instant the user taps +/- or checks
    /// the item, itemState[key] exists and wins permanently — their own
    /// choice is never overwritten by a later refinement.
    private func defaultQty(category: PackingCategory, name: String) -> Int {
        if let hint = aiHints?.qty[PackingListEngine.itemKey(category, name)], hint.qty > 0 {
            return hint.qty
        }
        if ItemDatabase.isShared(category: category, name: name) { return 1 }
        let travelers = max(1, min(100, trip.travelers))
        switch ItemDatabase.qtyScale(category: category, name: name) {
        case .day: return travelers * min(tripDays, Self.qtyDailyCap)
        case .few: return travelers * min(Int(ceil(Double(tripDays) / 3)), Self.qtyFewCap)
        case .trip: return travelers
        }
    }

    init(trip: Trip) {
        self.trip = trip
        // Reopening a trip's list shouldn't show a spinner for data already
        // in hand. If this trip's state was fetched earlier this session,
        // start from it and render immediately; load() still runs and
        // refreshes in the background.
        if let userId = ProfileGenderCache.userId,
           let cached = PackingStateRepository.cached[PackingStateRepository.cacheKey(tripId: trip.id, userId: userId)] {
            self.userId = userId
            itemState = cached.itemState
            dismissed = cached.dismissed
            customItems = cached.customItems
            isFinished = cached.finished
            userGender = ProfileGenderCache.gender ?? ""
            isLoading = false
        }
    }

    func load() async {
        // Only block the screen when there is genuinely nothing to show —
        // a refresh over seeded data happens behind the already-rendered list.
        let showSpinner = itemState.isEmpty && dismissed.isEmpty && customItems.isEmpty
        isLoading = showSpinner
        defer { isLoading = false }
        do {
            userId = try await supabase.auth.session.user.id
            guard let userId else { return }

            async let stateTask = packingStateRepository.fetch(tripId: trip.id, userId: userId)
            async let profileRow: ProfileGenderRow? = try? await supabase
                .from("profiles").select("gender,name").eq("id", value: userId).single().execute().value

            let state = try await stateTask
            itemState = state.itemState
            dismissed = state.dismissed
            customItems = state.customItems
            isFinished = state.finished
            let profile = await profileRow
            userGender = profile?.gender ?? ""
            ProfileGenderCache.userId = userId
            ProfileGenderCache.gender = userGender
            // Trust the last known membership for this trip so a returning
            // member renders the same union the other member sees, instead
            // of a solo list that only corrects itself once the async
            // membership fetch below lands (that gap is what made two
            // people see different item counts for the same list).
            listGender = Self.cachedListGender(tripId: trip.id) ?? userGender

            liveWeatherFlags = await weatherService.liveFlags(for: trip)
            rebuildList()

            await collab.start(
                tripId: trip.id, myUserId: userId, myName: profile?.name ?? "You"
            ) { [weak self] remoteItemState in
                Task { @MainActor in
                    self?.applyRemoteItemState(remoteItemState)
                }
            }

            await upgradeToSharedListGenderIfNeeded(myUserId: userId)
        } catch {
            errorMessage = "Couldn't load this packing list. Please try again."
        }
    }

    /// Only a trip genuinely shared with another real member (trip_members,
    /// not just who's currently online) should union both genders — a solo
    /// trip keeps showing just the viewer's own gender-specific items.
    /// Mirrors web's `if (otherMembers.length) { listGender = ... }` in
    /// packing-list.js's initRealtimeCollab().
    private func upgradeToSharedListGenderIfNeeded(myUserId: UUID) async {
        guard let members = try? await tripRepository.fetchTripMembers(tripId: trip.id) else { return }
        let otherMembers = members.filter { $0.userId != myUserId }
        /* Kept so the collab bar can fall back to "this trip is shared
           with X" when nobody is live. Presence answers "is anyone looking
           right now"; this answers "is this a shared trip at all", and the
           bar should show either way — same as web's _renderPresence(). */
        tripMateNames = otherMembers.compactMap { $0.name }.filter { !$0.isEmpty }
        let isShared = !otherMembers.isEmpty
        let resolved: Gender = isShared ? Self.sharedGender(for: members, myGender: userGender) : userGender
        Self.cacheListGender(isShared ? resolved : nil, tripId: trip.id)
        guard listGender != resolved else { return }
        listGender = resolved
        rebuildList()
    }

    /// Pull in what trip-mates have packed, on demand.
    ///
    /// The live broadcast channel only delivers while both people are in
    /// the list at the same moment, which for two people packing for one
    /// trip is almost never — so without this there was no way at all to
    /// see what someone else had already packed. Port of web's
    /// `_syncSharedPackState()` / "Update collaborative list" button.
    ///
    /// Merges `packed`/`qty` only. dismissed and customItems are personal
    /// curation; the server doesn't return them and the live path never
    /// merged them either.
    func syncSharedPackState() async {
        guard let userId else { return }
        isSyncingShared = true
        defer { isSyncingShared = false }

        let rows = await packingStateRepository.fetchTripPackingStates(tripId: trip.id)
        var changed = false
        for row in rows where row.userId != userId {
            for (key, remote) in row.itemState {
                let mine = itemState[key]
                guard mine?.packed != remote.packed else { continue }
                itemState[key] = ItemState(packed: remote.packed, qty: remote.qty > 0 ? remote.qty : (mine?.qty ?? 1))
                changed = true
            }
        }
        guard changed else { return }
        save()
        rebuildList()
    }

    /// What gender a SHARED trip's list should be built for.
    ///
    /// Sharing a trip used to mean unioning the male and female item sets
    /// outright, because the members RPC returned only name/avatar/role —
    /// there was no way to know who was actually on the trip, and hiding a
    /// gendered item from someone who needed it is the worse failure. The
    /// cost was a Dress and a Makeup Bag on a trip of three men.
    ///
    /// Now that the RPC returns gender, the union only has to be as wide as
    /// the people on the trip. Everyone male -> the male list. Everyone
    /// female -> the female list. Mixed, or ANYONE whose gender is unknown
    /// (never set it, or an un-migrated project), falls back to the union —
    /// an unknown member might be the one who needs the item.
    private static func sharedGender(for members: [TripRepository.TripMember], myGender: Gender) -> Gender {
        var genders = Set<String>()
        for member in members {
            guard let g = member.gender?.lowercased(), g == "male" || g == "female" else {
                return PackingListEngine.sharedListGender
            }
            genders.insert(g)
        }
        // The RPC can omit the caller when a project hasn't migrated; make
        // sure the viewer's own gender is always represented.
        if myGender == "male" || myGender == "female" { genders.insert(myGender) }
        guard genders.count == 1, let only = genders.first else {
            return PackingListEngine.sharedListGender
        }
        return only
    }

    /// Last RESOLVED list gender per trip, not merely "is this shared".
    /// There is no synchronous way to know membership before the first
    /// fetch for a trip, and caching the boolean meant every reopen of a
    /// shared trip painted the full male+female union and then corrected
    /// itself — a visible jump in the item count. A legacy `true` still
    /// reads as the union, so an old cache degrades to the old behaviour
    /// rather than to a wrong gender.
    private static func sharedKey(_ tripId: String) -> String { "pm_trip_shared_\(tripId)" }

    private static func cachedListGender(tripId: String) -> Gender? {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: sharedKey(tripId)) {
            return (raw == "male" || raw == "female" || raw == PackingListEngine.sharedListGender) ? raw : nil
        }
        return defaults.bool(forKey: sharedKey(tripId)) ? PackingListEngine.sharedListGender : nil
    }

    private static func cacheListGender(_ value: Gender?, tripId: String) {
        if let value {
            UserDefaults.standard.set(value, forKey: sharedKey(tripId))
        } else {
            UserDefaults.standard.removeObject(forKey: sharedKey(tripId))
        }
    }

    func stopCollaboration() {
        Task { await collab.stop() }
    }

    /// Merges a remote item_state map into local state — only updates keys
    /// whose packed/qty actually differ, matching the web app's change
    /// detection exactly (not a blanket overwrite).
    private func applyRemoteItemState(_ remote: [String: ItemState]) {
        var changed = false
        for (key, value) in remote {
            if itemState[key]?.packed != value.packed || itemState[key]?.qty != value.qty {
                itemState[key] = value
                changed = true
            }
        }
        guard changed else { return }
        rebuildList()
    }

    private struct ProfileGenderRow: Decodable {
        let gender: String?
        let name: String?
    }

    /// The live-forecast override, fetched once per load.
    ///
    /// It has to be stored rather than passed in, because every rebuild
    /// after the first one used to pass nil — so checking a single item,
    /// or the shared-gender upgrade landing, silently dropped it. A
    /// Barcelona trip showed Cold/Rainy/Hiking/Camping and 90 items where
    /// web, which re-reads its cached flags on every render, showed Windy
    /// too and 92.
    private var liveWeatherFlags: LiveWeatherFlags?

    private func rebuildList() {
        let profile = TripProfileBuilder.build(
            TripProfileInput(
                destination: trip.destination, fromDate: trip.fromDate,
                destinationCountry: trip.destinationCountry,
                activityCategories: trip.activityCategories, id: trip.id,
                weatherTags: trip.weatherTags
            ),
            liveWeather: liveWeatherFlags
        )
        self.profile = profile

        let keys = PackingListEngine.suggestedItemKeys(
            profile: profile, userGender: listGender, dismissed: dismissed, customItems: customItems
        )

        var grouped: [PackingCategory: [DisplayItem]] = [:]
        var order: [PackingCategory] = []
        for key in keys {
            let parts = key.components(separatedBy: "::")
            guard parts.count == 2, let category = PackingCategory(rawValue: parts[0]) else { continue }
            let name = parts[1]
            // max(1,) because a quantity of 0 is meaningless on a packing
            // list and must never reach the UI. Neither +/- button can
            // produce one (both floor at 1), but itemState is persisted,
            // shared between web and native, and merged from other trip
            // members — so a stored 0 from any older client would otherwise
            // render as "x0" forever with no way to tell where it came from.
            let stored = itemState[key]
            let state = stored.map { ItemState(packed: $0.packed, qty: max(1, $0.qty)) }
                ?? ItemState(qty: defaultQty(category: category, name: name))
            let isCustom = (customItems[category.rawValue] ?? []).contains(name)
            if grouped[category] == nil { order.append(category) }
            // The reason is about the adjusted number, so it's dropped once
            // the user has set their own quantity — at that point it's
            // explaining a figure that's no longer on screen.
            let reason = stored == nil ? aiHints?.qty[key]?.why : nil
            grouped[category, default: []].append(
                DisplayItem(key: key, category: category, name: name, packed: state.packed,
                            qty: state.qty, isCustom: isCustom, reason: reason)
            )
        }

        /* AI-added, destination-specific items. Appended as their own
           section rather than merged into a catalogue category, so it stays
           obvious which items the engine suggested and which a model
           proposed — and so they can't be caught by the dedupe-by-name pass
           in suggestedItemKeys or by alwaysSuggestCategories. */
        func appendAIItems(_ items: [PackingHintsService.Hints.AddedItem], into category: PackingCategory) {
            for item in items {
                let key = PackingListEngine.itemKey(category, item.name)
                if dismissed.contains(key) { continue }
                let state = itemState[key] ?? ItemState(qty: max(1, item.qty))
                if grouped[category] == nil { order.append(category) }
                grouped[category, default: []].append(
                    DisplayItem(key: key, category: category, name: item.name,
                                packed: state.packed, qty: state.qty, isCustom: false,
                                reason: item.why, aiIcon: item.icon)
                )
            }
        }
        /* One section, last, after every required category: everything the
           model proposed is "just in case" as far as the user is concerned,
           and two AI headers in a row only read as clutter. */
        appendAIItems((aiHints?.added ?? []) + (aiHints?.maybe ?? []), into: .aiSuggested)

        itemsByCategory = order.map { ($0, grouped[$0] ?? []) }
        /* Engine suggestions only — the AI shelf is explicitly optional and
           web counts it the same way (`renderStats`'s `all` is
           getSuggestedItemKeys() and nothing else). Counting `aiKeys` here
           made this screen say 100 for a trip the Home ring and the Profile
           list both called 90. */
        totalCount = keys.count
        packedCount = keys.filter { (itemState[$0]?.packed ?? false) }.count
    }

    // MARK: AI hints

    /// Reads whatever the server already stored for this trip. A plain
    /// RLS-guarded SELECT — no model call, no serverless invocation — so
    /// opening a packing list normally costs nothing.
    ///
    /// NewTripViewModel starts a refinement the moment a trip is created,
    /// so the row is usually already there. A trip created before this
    /// existed, or one whose dates/activities were edited since, gets one
    /// silent refinement here instead.
    func loadAiHints() async {
        let currentHash = PackingListEngine.hintsInputsHash(trip: trip)
        if let result = await hintsService.load(tripId: trip.id, currentInputsHash: currentHash) {
            aiHints = result.hints
            aiHintsStale = result.isStale
            rebuildList()
        }
        if aiHints == nil || aiHintsStale { await refineWithAi() }
    }

    /// Generates hints. Nobody asked for this directly — it runs on the
    /// user's behalf — so every failure is swallowed and the list simply
    /// stays as the deterministic engine produced it. Once per screen; the
    /// server's 10/hr per-user limit is the real backstop.
    private func refineWithAi() async {
        guard !didTryRefine else { return }
        didTryRefine = true
        guard let hints = try? await hintsService.refine(trip: trip) else { return }
        aiHints = hints
        aiHintsStale = false
        rebuildList()
    }

    func togglePacked(_ item: DisplayItem) {
        var state = itemState[item.key] ?? ItemState(qty: defaultQty(category: item.category, name: item.name))
        state.packed.toggle()
        itemState[item.key] = state
        rebuildList()
        save()
    }

    func incrementQty(_ item: DisplayItem) {
        var state = itemState[item.key] ?? ItemState(qty: defaultQty(category: item.category, name: item.name))
        state.qty += 1
        itemState[item.key] = state
        rebuildList()
        save()
    }

    func decrementQty(_ item: DisplayItem) {
        var state = itemState[item.key] ?? ItemState(qty: defaultQty(category: item.category, name: item.name))
        state.qty = max(1, state.qty - 1)
        itemState[item.key] = state
        rebuildList()
        save()
    }

    /// Dismissing an Essentials/Electronics item is a no-op in
    /// PackingListEngine (ALWAYS_SUGGEST_CATS) — still safe to call from
    /// the UI, it just won't hide.
    func dismiss(_ item: DisplayItem) {
        if item.isCustom {
            customItems[item.category.rawValue]?.removeAll { $0 == item.name }
        } else {
            dismissed.insert(item.key)
        }
        itemState.removeValue(forKey: item.key)
        rebuildList()
        save()
    }

    func addCustomItem() {
        let name = newCustomItemName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        customItems[newCustomItemCategory.rawValue, default: []].append(name)
        // Restoring a dismissed stock item by typing its exact name back in
        // matches the web app's "add item" behavior.
        dismissed.remove(PackingListEngine.itemKey(newCustomItemCategory, name))
        newCustomItemName = ""
        rebuildList()
        save()
    }

    func toggleFinished() {
        isFinished.toggle()
        save()
    }

    private func save() {
        guard let userId else { return }
        let state = PackingState(itemState: itemState, dismissed: dismissed, customItems: customItems, finished: isFinished)
        Task { await packingStateRepository.save(tripId: trip.id, userId: userId, state: state) }
        // See RealtimeCollabManager's type-level comment for why this
        // (not postgres_changes) is what's actually relied on to reach
        // another trip member live.
        Task { await collab.broadcastPackUpdate(itemState: itemState) }
    }
}


/// The signed-in user's id and profile gender, remembered for the life of
/// the process so a packing list opened a second time can seed itself
/// synchronously rather than waiting on a profile round-trip just to know
/// which gendered items to show.
@MainActor
enum ProfileGenderCache {
    static var userId: UUID?
    static var gender: Gender?
}
