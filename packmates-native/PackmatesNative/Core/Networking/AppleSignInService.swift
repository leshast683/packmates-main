import AuthenticationServices
import CryptoKit
import Foundation
import Supabase

/// Sign in with Apple, exchanged for a Supabase session.
///
/// The App ID has carried `com.apple.developer.applesignin` since the
/// Capacitor build shipped; SocialSignInRow has had the button since it
/// was written. Only the flow between them was missing.
///
/// Native sign-in uses `signInWithIdToken`, not the OAuth redirect dance
/// the web would need: Apple hands back an ID token directly, so there is
/// no browser hop, no redirect URL to allow-list, and nothing to come back
/// to if the user switches apps mid-flow.
@MainActor
final class AppleSignInService: NSObject {
    enum AppleSignInError: Error {
        /// The sheet closed without an authorization. Never worth a banner:
        /// the person just did it.
        case cancelled
        /// The sheet couldn't get as far as asking, because the device has
        /// no Apple Account signed in. Actionable, unlike "try again".
        case noAppleAccount
        case noIdentityToken
    }

    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
    /// The unhashed nonce, kept only for the length of one request.
    ///
    /// Apple signs the SHA-256 of this into the ID token; Supabase verifies
    /// that the raw value we send hashes to the one in the token. Without
    /// it an ID token captured elsewhere could be replayed against this
    /// project.
    private var currentNonce: String?

    func signIn() async throws -> ASAuthorizationAppleIDCredential {
        let nonce = Self.randomNonce()
        currentNonce = nonce

        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    /// The raw nonce for the credential the last `signIn()` returned.
    var nonceForExchange: String? { currentNonce }

    /// Closing the sheet does not reliably arrive as `.canceled`.
    ///
    /// Dismissing it on a device with no Apple Account signed in comes
    /// back as `.unknown`, which the first version of this reported as
    /// "Apple sign-in didn't complete" — a scary banner for something the
    /// person had just chosen to close. `.notHandled` is the same shape.
    /// `.failed` and `.invalidResponse` are genuine failures and still
    /// surface.
    private static func mapped(_ error: Error) -> Error {
        guard let code = (error as? ASAuthorizationError)?.code else { return error }
        switch code {
        case .canceled, .notHandled: return AppleSignInError.cancelled
        case .unknown:               return AppleSignInError.noAppleAccount
        default:                     return error
        }
    }

    // MARK: - Nonce

    private static func randomNonce(length: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: length)
        // SecRandomCopyBytes, not a seeded PRNG: this value is the only
        // thing binding the token to this request.
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            return UUID().uuidString + UUID().uuidString
        }
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        return String(bytes.map { charset[Int($0) % charset.count] })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

extension AppleSignInService: ASAuthorizationControllerDelegate {
    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        Task { @MainActor in
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                continuation?.resume(throwing: AppleSignInError.noIdentityToken)
                continuation = nil
                return
            }
            continuation?.resume(returning: credential)
            continuation = nil
        }
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        Task { @MainActor in
            continuation?.resume(throwing: Self.mapped(error))
            continuation = nil
        }
    }
}

extension AppleSignInService: ASAuthorizationControllerPresentationContextProviding {
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }
}
