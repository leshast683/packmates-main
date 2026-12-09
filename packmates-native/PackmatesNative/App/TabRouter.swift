import Observation
import SwiftUI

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

    /* Each stacked tab's navigation path lives here rather than inside its
       view, because the tab BAR needs to be able to reset it. Tapping
       "Home" while a trip was pushed on top of Home used to just re-select
       a tab that was already selected — nothing moved, and you stayed on
       the trip. A tab button should get you to that tab's root.

       Anything pushed onto one of these paths must go through a
       `NavigationLink(value:)` and a matching `.navigationDestination`.
       The view-taking `NavigationLink { destination }` still pushes, but
       it does NOT appear in the bound path — so clearing the path left
       such a screen exactly where it was, which is why "Home" did nothing
       from a trip opened off a Home card. */
    var homePath = NavigationPath()
    var discoverPath = NavigationPath()
    var packingPath = NavigationPath()

    func select(_ tab: Tab) {
        // Reset before switching so the destination is always its root,
        // whether you were already on that tab or coming from another.
        switch tab {
        case .home:     homePath = NavigationPath()
        case .discover: discoverPath = NavigationPath()
        case .packing:  packingPath = NavigationPath()
        case .newTrip, .profile: break
        }
        selected = tab
    }
}

/// Everything the Home tab can push.
///
/// Carries the trip's **id**, not the Trip itself: `Trip` is only
/// Equatable (its nested `AirlineName` has two decodable shapes), and a
/// path value has to be Hashable. Resolving the id against the view
/// model at push time also means a trip edited elsewhere renders fresh
/// rather than from a snapshot taken when the link was built.
enum HomeRoute: Hashable {
    case tripOverview(String)
    case packingList(String)
    case newTrip
}
