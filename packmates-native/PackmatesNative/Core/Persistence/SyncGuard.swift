import Foundation

/// Ports the grace-period guard from auth.js's `DB` object (SYNC_GRACE_MS =
/// 4000ms): a background pull of server state must never clobber a local
/// write that happened within the last few seconds. Each repository keeps
/// one `SyncGuard` keyed by whatever id it manages (trip id, etc.) so
/// multiple in-flight writes don't interfere with each other.
actor SyncGuard<Key: Hashable> {
    private var lastWriteAt: [Key: Date] = [:]
    private let graceInterval: TimeInterval

    init(graceInterval: TimeInterval = 4.0) {
        self.graceInterval = graceInterval
    }

    /// Call immediately after writing `key`'s state locally.
    func markDirty(_ key: Key) {
        lastWriteAt[key] = Date()
    }

    /// Call before applying a remote pull for `key`. If true, the pull
    /// should be merged carefully (or deferred) rather than used to replace
    /// local state outright.
    func isWithinGrace(_ key: Key) -> Bool {
        guard let last = lastWriteAt[key] else { return false }
        return Date().timeIntervalSince(last) < graceInterval
    }

    func clear(_ key: Key) {
        lastWriteAt.removeValue(forKey: key)
    }
}
