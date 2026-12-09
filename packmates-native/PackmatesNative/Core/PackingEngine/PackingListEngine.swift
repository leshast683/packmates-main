import Foundation

/// Port of getSuggestedItemKeys() — the canonical "what's on the packing
/// list for this trip" computation. Both packing-list.html and
/// tripPreview.html's sidebar call the JS equivalent so they can never
/// again independently drift on what counts as suggested; this is the
/// single Swift equivalent for the native app.
enum PackingListEngine {
    /// Categories suggested on every trip, regardless of weather or
    /// activities.
    ///
    /// This used to also mean "cannot be deleted": suggestedItemKeys
    /// ignored `dismissed` for them, so tapping ✕ on a Passport or a
    /// Laptop recorded the dismissal and then re-suggested the item
    /// anyway. The delete button was right there and silently did
    /// nothing. Every category is deletable now; being universal is a
    /// separate question from whether the user may remove one.
    static let alwaysSuggestCategories: Set<PackingCategory> = [.essentials, .electronics]

    /// Sentinel passed as `userGender` to union male+female suggestions —
    /// matches web's SHARED_LIST_GENDER ('__shared_list__') exactly. Only
    /// meant for trips genuinely shared with another real member; a solo
    /// trip should keep filtering to the viewer's own gender.
    static let sharedListGender: Gender = "__shared_list__"

    /// How wide the union actually has to be for the people on a trip.
    ///
    /// `get_trip_member_profiles` returns each member's gender, so an
    /// all-male trip gets the male list and an all-female one the female
    /// list — unioning both put a Dress and a Makeup Bag on a list for
    /// two men. Mixed, or ANYONE whose gender is unknown (never set, or a
    /// project that hasn't run the migration that added the column),
    /// falls back to the union: an unknown member might be the one who
    /// needs the item.
    ///
    /// Lives here, not on a view model, because the Home ring and the
    /// packing list both have to reach the same answer — Home kept
    /// flipping straight to the union and showed 107 against the list's
    /// 92 for one trip. Port of packing-list.js's `_sharedGenderFor`.
    static func sharedGender(forMemberGenders genders: [String?], myGender: Gender) -> Gender {
        var found = Set<String>()
        for raw in genders {
            guard let g = raw?.lowercased(), g == "male" || g == "female" else { return sharedListGender }
            found.insert(g)
        }
        // The RPC can omit the caller on an un-migrated project; make sure
        // the viewer's own gender is always represented.
        if myGender == "male" || myGender == "female" { found.insert(myGender) }
        guard found.count == 1, let only = found.first else { return sharedListGender }
        return only
    }

    static func itemKey(_ category: PackingCategory, _ name: String) -> String {
        "\(category.rawValue)::\(name)"
    }

    /// Category AI-added packing hints live in — matches web's
    /// AI_HINT_CATEGORY ('__ai__') in lib/packing-items.js. A sentinel
    /// rather than a readable name so each client can translate it for
    /// display ("For Lisbon") without the server picking a language.
    static let aiHintCategory = "__ai__"

    /// Port of hintsInputsHash() in lib/packing-items.js. Identifies the
    /// trip inputs a set of AI hints was generated from, so a client can
    /// tell "still valid" from "the trip was edited since".
    ///
    /// This MUST agree with the JS character for character: the hash is
    /// written by the server (which runs the JS) and compared here. Any
    /// divergence wouldn't error, it would just mark every trip's hints
    /// permanently stale, so the pieces that are easy to get subtly wrong
    /// are pinned deliberately:
    ///   - `.utf16` matches JS charCodeAt, which yields UTF-16 code units,
    ///     not Unicode scalars — they differ for emoji and anything else
    ///     outside the BMP, which a destination name can contain.
    ///   - `&*` matches JS's implicit mod-2^32 truncation when `^` coerces
    ///     its operand with ToInt32.
    static func hintsInputsHash(trip: Trip) -> String {
        let parts = [
            trip.destination.lowercased().trimmingCharacters(in: .whitespacesAndNewlines),
            (trip.destinationCountry ?? "").lowercased().trimmingCharacters(in: .whitespacesAndNewlines),
            trip.fromDate ?? "",
            trip.toDate ?? "",
            String(trip.travelers),
            trip.activityCategories.sorted().joined(separator: ","),
            trip.weatherTags.sorted().joined(separator: ","),
            (trip.travelMode ?? "").lowercased().trimmingCharacters(in: .whitespaces),
        ].joined(separator: "|")

        var h: UInt32 = 5381
        for unit in parts.utf16 { h = (h &* 33) ^ UInt32(unit) }
        return String(h, radix: 36)
    }

    /// Only the two binary genders get a filtered list: male sees the unisex
    /// items plus the male ones, female the unisex plus the female ones.
    /// Everything else — nonbinary, an unset gender, and the shared-trip
    /// sentinel — gets the union of both, so nothing gendered is hidden from
    /// someone who didn't pick one of the two. Mirrors getSuggestedItemKeys
    /// in lib/packing-items.js; see its comment for why the union is decided
    /// here rather than left to the individual suggest rules.
    private static func suggested(_ item: PackingItem, profile: TripProfile, userGender: Gender) -> Bool {
        (userGender == "male" || userGender == "female")
            ? item.suggest(profile, userGender)
            : (item.suggest(profile, "male") || item.suggest(profile, "female"))
    }

    static func suggestedItemKeys(
        profile: TripProfile,
        userGender: Gender,
        dismissed: Set<String>,
        /// Keyed by raw category string (e.g. "Clothing"), matching the
        /// wire format of packing_state.custom_items exactly — not
        /// PackingCategory, to avoid Dictionary<Enum, _> Codable ambiguity
        /// against that plain jsonb object.
        customItems: [String: [String]] = [:]
    ) -> [String] {
        var keys: [String] = []
        var seenNames = Set<String>()

        for (category, items) in ItemDatabase.all {
            for item in items {
                guard suggested(item, profile: profile, userGender: userGender) else { continue }
                if dismissed.contains(itemKey(category, item.name)) { continue }
                let normName = item.name.lowercased().trimmingCharacters(in: .whitespaces)
                if seenNames.contains(normName) { continue }
                seenNames.insert(normName)
                keys.append(itemKey(category, item.name))
            }
        }

        for (categoryRaw, names) in customItems {
            for name in names {
                keys.append("\(categoryRaw)::\(name)")
            }
        }

        return keys
    }

    // MARK: - Gender badge

    /// A synthetic profile with every flag true, and its all-false
    /// counterpart - together they probe an item's `suggest` closure at
    /// both extremes, which is enough to tell whether it's reachable at
    /// all for a given gender (an OR-of-conditions predicate only needs
    /// one extreme to be true to prove it's reachable). Port of
    /// packing-list.js's _ALL_P / _ALL_P_FALSE.
    private static let allTrueProfile = TripProfile(
        hot: true, cold: true, freezing: true, bitterCold: true, snowy: true, rainy: true, windy: true,
        beach: true, ski: true, hiking: true, camping: true, swimming: true,
        gym: true, business: true, nightOut: true, baby: true, themePark: true,
        festival: true, roadTrip: true, citySightseeing: true, dining: true,
        cruise: true, isInternational: true, springAllergy: true, sarongDest: true
    )
    private static let allFalseProfile = TripProfile()

    private static func couldEverSuggest(_ item: PackingItem, gender: Gender) -> Bool {
        item.suggest(allTrueProfile, gender) || item.suggest(allFalseProfile, gender)
    }

    /// Port of packing-list.js's getItemGender() - nil for an item
    /// suggested to everyone (or to neither gender), "male"/"female" only
    /// for one suggested exclusively to that gender.
    static func itemGender(category: PackingCategory, name: String) -> Gender? {
        guard let item = ItemDatabase.all.first(where: { $0.category == category })?.items.first(where: { $0.name == name }) else {
            return nil
        }
        let forMale = couldEverSuggest(item, gender: "male")
        let forFemale = couldEverSuggest(item, gender: "female")
        if forMale && !forFemale { return "male" }
        if !forMale && forFemale { return "female" }
        return nil
    }

    /// Port of packing-icons.js's getIconGenderMark() - Accessories items
    /// (earrings/bracelet/chain/necklace/ring) always render with gendered
    /// icon art even though some are suggested to everyone, so itemGender()
    /// alone would miss them. Only an explicit "male" counts as male;
    /// everything else (female/nonbinary/unset) defaults to female,
    /// matching getItemIcon()'s own art-variant choice.
    static func iconGenderMark(name: String, userGender: Gender) -> Gender? {
        let n = name.lowercased()
        guard n.contains("earring") || n.contains("bracelet") || n.contains("chain")
            || n.contains("necklace") || n.contains("ring") else { return nil }
        return userGender == "male" ? "male" : "female"
    }
}
