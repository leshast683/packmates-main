import Foundation

/// Mirrors the constants in auth.js (_SB_URL / _SB_KEY). These are the
/// public anon/publishable key, safe to embed in the client the same way
/// the web app does — no secrets manager needed.
enum Config {
    static let supabaseURL = URL(string: "https://ocwqpeyfxsovkqbmzlgh.supabase.co")!
    static let supabaseAnonKey = "sb_publishable_xS8gLHbIxrR62lI178O3ag_DtXp66Rv"
}
