import Observation

/// Lets a tab's own content (e.g. New Trip, after creating a trip) switch
/// the TabView's selection — SwiftUI's TabView has no other clean way for
/// a child view to change its own parent's selection without this kind of
/// shared, injected state.
@MainActor
@Observable
final class TabRouter {
    enum Tab: Hashable {
        case home, discover, packing, newTrip, profile
    }

    var selected: Tab = .home
}
