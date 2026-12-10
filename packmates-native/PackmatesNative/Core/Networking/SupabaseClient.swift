import Foundation
import Supabase

/// Single shared Supabase client instance. Session persistence is
/// Keychain-backed — the native equivalent of
/// capacitor-secure-storage-plugin in auth.js, verified end-to-end in
/// Phase 1 (kill-and-relaunch session restore test).
///
/// Storage is `DeviceOnlyKeychainStorage` rather than the SDK's default,
/// so the session can't ride along in a device backup and come back alive
/// on someone else's phone. See that file for why.
let supabase = SupabaseClient(
    supabaseURL: Config.supabaseURL,
    supabaseKey: Config.supabaseAnonKey,
    options: SupabaseClientOptions(
        auth: SupabaseClientOptions.AuthOptions(storage: DeviceOnlyKeychainStorage())
    )
)
