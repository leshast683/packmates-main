import Foundation

/// Local on-device feed storage, matching the web app's localStorage-only
/// `pm_notifications_{email}` — keyed by user id here instead, one JSON
/// file per user under Application Support, nothing synced to Supabase.
actor NotificationStore {
    private let fileURL: URL
    private var entries: [NotificationEntry]

    init(userId: UUID) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        fileURL = dir.appendingPathComponent("packmates-notifications-\(userId.uuidString).json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([NotificationEntry].self, from: data) {
            entries = decoded
        } else {
            entries = []
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        /* This file is the person's trips, their packmates' names and what
           they were told about them, in plaintext JSON. Two defaults made
           that worse than it needed to be: it was readable whenever the
           device was unlocked-since-boot, and it was copied into every
           iTunes/iCloud backup. `.completeUntilFirstUserAuthentication`
           matches what the session itself now uses, and a notification
           feed has no business in a backup — it rebuilds itself from the
           next check pass. */
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        excludeFromBackup()
    }

    private func excludeFromBackup() {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = fileURL
        try? url.setResourceValues(values)
    }

    func all() -> [NotificationEntry] {
        entries.sorted { $0.time > $1.time }
    }

    func exists(dedupId: String) -> Bool {
        entries.contains { $0.dedupId == dedupId }
    }

    /// Returns false (no-op) if `dedupId` already exists — matches push()'s
    /// dedup-reject behavior in notifications.js.
    @discardableResult
    func push(type: NotificationType, text: String, tripName: String?, dedupId: String) -> Bool {
        guard !exists(dedupId: dedupId) else { return false }
        let entry = NotificationEntry(type: type, text: text, tripName: tripName, dedupId: dedupId)
        entries.append(entry)
        persist()
        /* Announced here rather than at each call site, because this one
           function is what every producer already funnels through — the
           same reason PackingStateRepository.save posts its own change.
           Dedup has already run, so a toast only ever fires for an entry
           that genuinely is new. */
        Task { @MainActor in
            NotificationCenter.default.post(name: .inAppNotificationDidArrive, object: entry)
        }
        return true
    }

    func markRead(id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].read = true
        persist()
    }

    func markAllRead() {
        for index in entries.indices { entries[index].read = true }
        persist()
    }

    func clearAll() {
        entries = []
        persist()
    }
}
