import Foundation

/// Per-item packed/quantity state, keyed by "Category::Name" (see
/// PackingListEngine.itemKey) — mirrors packing_state.item_state's shape.
struct ItemState: Codable, Sendable, Equatable {
    var packed: Bool = false
    var qty: Int = 1
}

/// Mirrors packing_state's row shape, minus trip_id/user_id (the primary
/// key, supplied separately by the repository). Note this is PER-USER, not
/// shared across travelers on the same trip — each person packing a trip
/// has their own row.
struct PackingState: Sendable, Equatable {
    var itemState: [String: ItemState] = [:]
    var dismissed: Set<String> = []
    /// Keyed by raw category string, matching the jsonb wire format
    /// exactly (see PackingListEngine.suggestedItemKeys's doc comment).
    var customItems: [String: [String]] = [:]
    var finished: Bool = false
}
