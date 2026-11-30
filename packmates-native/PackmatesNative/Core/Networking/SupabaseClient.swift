import Foundation
import Supabase

/// Single shared Supabase client instance. Session persistence uses
/// supabase-swift's built-in Keychain-backed storage by default — this is
/// the native equivalent of capacitor-secure-storage-plugin in auth.js,
/// verified end-to-end in Phase 1 (kill-and-relaunch session restore test).
let supabase = SupabaseClient(
    supabaseURL: Config.supabaseURL,
    supabaseKey: Config.supabaseAnonKey
)
