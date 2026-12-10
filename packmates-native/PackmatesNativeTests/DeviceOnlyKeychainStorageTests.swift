import Testing
@testable import PackmatesNative
import Foundation
import Security

/// The session storage swap is the one change in this app that could log
/// every existing user out if it got the Keychain item identity even
/// slightly wrong, so it is tested directly rather than inferred — no
/// network, no credentials, no Supabase session involved.
@Suite("DeviceOnlyKeychainStorage", .serialized)
struct DeviceOnlyKeychainStorageTests {
    private let storage = DeviceOnlyKeychainStorage()

    /// Same service name the SDK's own KeychainLocalStorage uses.
    private static let service = "supabase.gotrue.swift"

    private func uniqueKey() -> String { "pm-test-\(UUID().uuidString)" }

    private func rawDelete(_ key: String) {
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: key,
        ] as CFDictionary)
    }

    /// Reads the item's protection class back out, which is the whole
    /// point of the change.
    private func accessibility(of key: String) -> String? {
        var result: AnyObject?
        let status = SecItemCopyMatching([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: key,
            kSecReturnAttributes as String: kCFBooleanTrue as Any,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ] as CFDictionary, &result)
        guard status == errSecSuccess, let attrs = result as? [String: Any] else { return nil }
        return attrs[kSecAttrAccessible as String] as? String
    }

    @Test("stores, reads back, and deletes")
    func roundTrip() throws {
        let key = uniqueKey()
        defer { rawDelete(key) }
        let payload = Data("session-blob".utf8)

        try storage.store(key: key, value: payload)
        #expect(try storage.retrieve(key: key) == payload)

        try storage.remove(key: key)
        #expect(try storage.retrieve(key: key) == nil)
    }

    @Test("what it writes is device-only, never backed up")
    func writesDeviceOnlyProtection() throws {
        let key = uniqueKey()
        defer { rawDelete(key) }

        try storage.store(key: key, value: Data("x".utf8))
        #expect(accessibility(of: key) == (kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String))
    }

    /// The compatibility guarantee: an existing signed-in user has an item
    /// written by the SDK's storage. If this stopped finding it, every
    /// user would be silently logged out on update.
    @Test("finds a session the SDK's own storage wrote, and tightens it in place")
    func migratesExistingSDKItem() throws {
        let key = uniqueKey()
        defer { rawDelete(key) }
        let payload = Data("pre-existing-session".utf8)

        // Exactly what KeychainLocalStorage writes: same class, service and
        // account, with the backup-able protection class.
        let status = SecItemAdd([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: key,
            kSecValueData as String: payload,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ] as CFDictionary, nil)
        #expect(status == errSecSuccess)
        #expect(accessibility(of: key) == (kSecAttrAccessibleAfterFirstUnlock as String))

        // The session survives...
        #expect(try storage.retrieve(key: key) == payload)
        // ...and is no longer backup-able afterwards.
        #expect(accessibility(of: key) == (kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String))
    }

    @Test("overwriting an existing item keeps it device-only")
    func overwriteKeepsProtection() throws {
        let key = uniqueKey()
        defer { rawDelete(key) }

        try storage.store(key: key, value: Data("first".utf8))
        try storage.store(key: key, value: Data("second".utf8))

        #expect(try storage.retrieve(key: key) == Data("second".utf8))
        #expect(accessibility(of: key) == (kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String))
    }

    @Test("a key that was never written reads as nil rather than throwing")
    func missingKeyReturnsNil() throws {
        #expect(try storage.retrieve(key: uniqueKey()) == nil)
    }

    @Test("removing something that isn't there is not an error")
    func removeMissingKeyIsNoOp() throws {
        #expect(throws: Never.self) { try storage.remove(key: uniqueKey()) }
    }
}
