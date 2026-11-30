import Foundation

/// Port of getSuggestedItemKeys() — the canonical "what's on the packing
/// list for this trip" computation. Both packing-list.html and
/// tripPreview.html's sidebar call the JS equivalent so they can never
/// again independently drift on what counts as suggested; this is the
/// single Swift equivalent for the native app.
enum PackingListEngine {
    /// Essentials and Electronics are always suggested — cannot be
    /// dismissed.
    static let alwaysSuggestCategories: Set<PackingCategory> = [.essentials, .electronics]

    static func itemKey(_ category: PackingCategory, _ name: String) -> String {
        "\(category.rawValue)::\(name)"
    }

    static func suggestedItemKeys(
        profile: TripProfile,
        userGender: Gender,
        dismissed: Set<String>,
        customItems: [PackingCategory: [String]] = [:]
    ) -> [String] {
        var keys: [String] = []
        var seenNames = Set<String>()

        for (category, items) in ItemDatabase.all {
            for item in items {
                guard item.suggest(profile, userGender) else { continue }
                if !alwaysSuggestCategories.contains(category), dismissed.contains(itemKey(category, item.name)) {
                    continue
                }
                let normName = item.name.lowercased().trimmingCharacters(in: .whitespaces)
                if seenNames.contains(normName) { continue }
                seenNames.insert(normName)
                keys.append(itemKey(category, item.name))
            }
        }

        for (category, names) in customItems {
            for name in names {
                keys.append(itemKey(category, name))
            }
        }

        return keys
    }
}
