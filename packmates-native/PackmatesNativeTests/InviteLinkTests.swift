import Testing
@testable import PackmatesNative
import Foundation

/// A universal link is attacker-reachable by definition — anyone can send
/// one in a message. These pin down that only a real packmatesai.com
/// invite opens the join sheet, and that everything else falls through to
/// the system rather than reaching the join RPC.
@Suite("InviteLink")
struct InviteLinkTests {
    private func code(_ string: String) -> String? {
        guard let url = URL(string: string) else { return nil }
        return InviteLink.inviteCode(from: url)
    }

    @Test("reads the code out of a real invite link")
    func acceptsRealInvite() {
        #expect(code("https://packmatesai.com/joinTrip.html?code=TMTA-PL47") == "TMTA-PL47")
        #expect(code("https://www.packmatesai.com/joinTrip.html?code=TMTA-PL47") == "TMTA-PL47")
    }

    @Test("is case-insensitive about the path and the code, as links in the wild are")
    func normalisesCase() {
        #expect(code("https://packmatesai.com/jointrip.html?code=tmta-pl47") == "TMTA-PL47")
    }

    @Test("ignores other pages on the site")
    func ignoresOtherPaths() {
        #expect(code("https://packmatesai.com/index.html?code=TMTA-PL47") == nil)
        #expect(code("https://packmatesai.com/?code=TMTA-PL47") == nil)
    }

    @Test("ignores look-alike hosts")
    func ignoresLookAlikeHosts() {
        // The AASA only covers packmatesai.com, but a link doesn't have to
        // come through the AASA to reach onOpenURL.
        #expect(code("https://packmatesai.com.evil.test/joinTrip.html?code=TMTA-PL47") == nil)
        #expect(code("https://evil.test/joinTrip.html?code=TMTA-PL47") == nil)
        #expect(code("https://notpackmatesai.com/joinTrip.html?code=TMTA-PL47") == nil)
    }

    @Test("refuses plain http")
    func refusesInsecureScheme() {
        #expect(code("http://packmatesai.com/joinTrip.html?code=TMTA-PL47") == nil)
    }

    @Test("a missing or empty code is not a code")
    func requiresACode() {
        #expect(code("https://packmatesai.com/joinTrip.html") == nil)
        #expect(code("https://packmatesai.com/joinTrip.html?code=") == nil)
    }

    @Test("rejects anything outside the invite alphabet")
    func rejectsJunkCodes() {
        for junk in ["../../etc/passwd", "'; DROP TABLE trips;--", "<script>", "%00", "AB CD", "ＡＢＣＤ"] {
            let encoded = junk.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? junk
            #expect(code("https://packmatesai.com/joinTrip.html?code=\(encoded)") == nil, "accepted: \(junk)")
        }
    }

    @Test("rejects an absurdly long code rather than asking the server about it")
    func rejectsOverlongCode() {
        #expect(code("https://packmatesai.com/joinTrip.html?code=\(String(repeating: "A", count: 400))") == nil)
    }
}
