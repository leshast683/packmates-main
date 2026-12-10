import Foundation
import Security
import Supabase

/// Keeps the signed-in session on THIS device only.
///
/// supabase-swift's default storage writes the session with
/// `kSecAttrAccessibleAfterFirstUnlock` — no `ThisDeviceOnly`. Keychain
/// items written that way travel in an encrypted device backup and can be
/// restored onto a different device, which for a long-lived refresh token
/// means someone restoring a backup gets a live, signed-in session rather
/// than a login prompt. `...ThisDeviceOnly` keeps the item out of every
/// backup and off every other device, which is what a session credential
/// should do; it costs nothing, because a session is re-obtainable by
/// logging in.
///
/// Uses the SDK's own service name so an already-signed-in user is found
/// and keeps their session — this is not a reset. The SDK's `set` updates
/// only `kSecValueData` when an item already exists, so an existing item
/// would keep its old, backup-able attribute forever; `store` below always
/// writes the attribute too, and `retrieve` upgrades an item it finds
/// still carrying the old one.
struct DeviceOnlyKeychainStorage: AuthLocalStorage {
    /// Matches KeychainLocalStorage's default, deliberately.
    private let service = "supabase.gotrue.swift"
    /// Computed, not a stored static: a `CFString` constant isn't Sendable,
    /// so holding one as shared mutable state doesn't compile under strict
    /// concurrency.
    private static var accessible: CFString { kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly }

    private func baseQuery(key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }

    func store(key: String, value: Data) throws {
        var add = baseQuery(key: key)
        add[kSecValueData as String] = value
        add[kSecAttrAccessible as String] = Self.accessible

        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let attributes: [String: Any] = [
                kSecValueData as String: value,
                kSecAttrAccessible as String: Self.accessible,
            ]
            try check(SecItemUpdate(baseQuery(key: key) as CFDictionary, attributes as CFDictionary))
        } else {
            try check(status)
        }
    }

    func retrieve(key: String) throws -> Data? {
        var query = baseQuery(key: key)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecReturnAttributes as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        // Absent is a normal answer, not a failure: it's what "nobody is
        // signed in" looks like. The SDK's own implementation throws here.
        if status == errSecItemNotFound { return nil }
        try check(status)

        guard let item = result as? [String: Any],
              let data = item[kSecValueData as String] as? Data else { return nil }

        // Written by an older build (or by the SDK's own storage) before
        // this existed — tighten it in place rather than waiting for the
        // next token refresh to rewrite it.
        if (item[kSecAttrAccessible as String] as? String) != (Self.accessible as String) {
            let attributes: [String: Any] = [kSecAttrAccessible as String: Self.accessible]
            _ = SecItemUpdate(baseQuery(key: key) as CFDictionary, attributes as CFDictionary)
        }
        return data
    }

    func remove(key: String) throws {
        let status = SecItemDelete(baseQuery(key: key) as CFDictionary)
        if status == errSecItemNotFound { return }
        try check(status)
    }

    private func check(_ status: OSStatus) throws {
        guard status != errSecSuccess else { return }
        throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [
            NSLocalizedDescriptionKey: "Keychain operation failed (OSStatus \(status))",
        ])
    }
}
