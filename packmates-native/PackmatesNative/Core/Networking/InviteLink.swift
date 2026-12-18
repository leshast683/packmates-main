import Foundation

/// Turns an incoming packmatesai.com universal link into something the app
/// can act on.
///
/// The site has served a matching
/// `/.well-known/apple-app-site-association` since the Capacitor build —
/// naming `YT69ZF4RX3.com.packmatesai.app` and `/joinTrip.html*`, which is
/// exactly the identity this app now builds as. So a shared invite link
/// was always *eligible* to open the app; nothing in the app had ever
/// looked at one.
///
/// Deliberately total and side-effect free: a link this doesn't recognise
/// returns nil, and the caller hands it back to the system, which opens
/// the web page as before. A link should never be able to leave the app on
/// a screen it can't explain.
enum InviteLink {
    /// `https://packmatesai.com/joinTrip.html?code=ABCD-2345`
    static func inviteCode(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "https",
              let host = components.host?.lowercased(),
              host == "packmatesai.com" || host == "www.packmatesai.com",
              components.path.lowercased().hasSuffix("/jointrip.html"),
              let raw = components.queryItems?.first(where: { $0.name.lowercased() == "code" })?.value
        else { return nil }

        return normalised(raw)
    }

    /// Codes are generated as two 4-character groups from a confusable-free
    /// alphabet (NewTripViewModel.generateInviteCode). Anything else is
    /// somebody's typo or somebody's probe, and either way the join RPC
    /// should not be asked about it.
    static func normalised(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count <= 32 else { return nil }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHJKLMNPQRSTUVWXYZ23456789-")
        guard !trimmed.isEmpty,
              trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else { return nil }
        return trimmed
    }
}
