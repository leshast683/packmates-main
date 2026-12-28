import Foundation

/// Tells the rest of the app that this user's packing state changed.
///
/// Every tab stays mounted for the whole session (RootView mounts all
/// five so switching tabs never re-loads), which is good for speed but
/// means a `.task` runs exactly once. Home's packing-progress ring and
/// Profile's Explorer level were both read at launch and then never
/// again: pack six items, go back to Home, and it still said whatever it
/// said when the app opened.
///
/// Posted from `PackingStateRepository.save` rather than from the view
/// model, because that one function is what every mutation already funnels
/// through — checking an item, changing a quantity, dismissing one, adding
/// a custom one, finishing the list. Anything added later gets this for
/// free instead of having to remember to announce itself.
extension Notification.Name {
    static let packingStateDidChange = Notification.Name("packmates.packingStateDidChange")

    /// Following/unfollowing a traveller. Same problem, same shape: the
    /// Profile packmates count was read once at launch, so adding someone
    /// from Discover left the number stale until the app was restarted.
    static let packmatesDidChange = Notification.Name("packmates.packmatesDidChange")

    /// A trip was deleted or left. The Packing tab resolves its trip once,
    /// in a `.task` that never runs again, so a trip deleted from Home was
    /// still sitting there (and still the Home hero's current trip) until
    /// the app restarted.
    static let tripsDidChange = Notification.Name("packmates.tripsDidChange")

    /// The packing list recomputed a trip's suggested total. Profile reads
    /// that stored number rather than recomputing, and its own load can
    /// easily win the race against the list's first render — so without
    /// this it showed the fallback count until something else refreshed it.
    static let suggestedTotalDidChange = Notification.Name("packmates.suggestedTotalDidChange")

    /// A new entry landed in the in-app feed. Carries the
    /// `NotificationEntry` as its `object`, so the toast can render the
    /// real thing — web shows one the moment `push()` accepts an entry,
    /// and the app showed nothing at all until you opened the bell.
    static let inAppNotificationDidArrive = Notification.Name("packmates.inAppNotificationDidArrive")

    /// The packing tier actually advanced. Carries the `BadgeTier` as its
    /// `object`. Posted rather than handled in place because the moment is
    /// worth showing wherever the person happens to be — the tier is
    /// recomputed by Profile, which is mounted but usually not on screen.
    static let badgeLevelDidAdvance = Notification.Name("packmates.badgeLevelDidAdvance")
}

/// Collapses a burst of changes into one refresh.
///
/// Ticking six checkboxes posts six notifications, and each listener's
/// refresh costs real network calls (a packing_state fetch per trip for
/// the stats). Without this, a fast tapper would queue six full reloads
/// and watch the numbers jump repeatedly. The delay is short enough to
/// still read as "right away".
@MainActor
final class RefreshCoalescer {
    private var task: Task<Void, Never>?
    private let delay: Duration

    init(delay: Duration = .milliseconds(350)) {
        self.delay = delay
    }

    func schedule(_ work: @escaping @MainActor () async -> Void) {
        task?.cancel()
        task = Task { [delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await work()
        }
    }

    deinit { task?.cancel() }
}
