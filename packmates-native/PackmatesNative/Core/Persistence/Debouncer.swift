import Foundation

/// Ports the `_debounce(key, fn, 2000)` pattern used throughout auth.js's
/// `DB` object for packing-state/trip saves. One `Debouncer` instance per
/// logical save target (e.g. one per trip's packing state).
actor Debouncer {
    private var task: Task<Void, Never>?
    private let delay: Duration

    init(delay: Duration = .seconds(2)) {
        self.delay = delay
    }

    func debounce(_ operation: @escaping @Sendable () async -> Void) {
        task?.cancel()
        task = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await operation()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
