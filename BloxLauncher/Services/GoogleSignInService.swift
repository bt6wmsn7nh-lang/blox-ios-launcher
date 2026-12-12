// Blox Launcher for iOS — Google sign-in.
//
// The PC launcher's Google flow (main.js openGoogleSignIn +
// auth-preload.js) is: open the live Blox site in its own window,
// let the site's own "Sign in with Google" run there, and watch
// the site's Firebase session appear in localStorage. iOS adapts
// that trick in two ways, in this order:
//
// PRIMARY — the WKWebView sheet (GoogleAuthWebView): the live site
// loads in a WKWebView; the user taps the site's "Sign in with
// Google" button; the Firebase popup opens as a second WKWebView
// (WKUIDelegate); the sheet polls localStorage every 500 ms for
// the firebase:authUser key, exactly like the PC auth-preload.
// The site falls back to signInWithRedirect on popup-blocked,
// which also lands back on the page and writes the same key, so
// the poll catches that too.
//
// FALLBACK — a real browser sign-in (this file): if Google refuses
// to sign in inside the embedded web view ("This browser or app
// may not be safe"), the login screen offers "Try the browser
// sign-in". That runs ASWebAuthenticationSession (Safari-based, so
// Google trusts it) against Google's OAuth endpoint with PKCE,
// then trades the Google id_token for a Firebase sign-in via the
// Identity Toolkit signInWithIdp REST endpoint — the same call the
// Firebase SDK's signInWithCredential(GoogleAuthProvider) makes
// under the hood.
//
// The fallback needs the Firebase project's *iOS* OAuth client ID
// (Config.googleIOSOAuthClientID). It does not exist yet: Jeffery
// must register an iOS app in the Firebase console (free) and
// paste it in — until then the fallback button says so honestly
// instead of failing silently. The primary WKWebView path needs
// nothing extra.
import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

enum GoogleSignInFallbackError: LocalizedError {
    /// The iOS OAuth client ID is not configured yet (see
    /// Config.googleIOSOAuthClientID).
    case notConfigured
    /// The user cancelled the browser sign-in. Not an error to show.
    case cancelled
    /// Anything else, with an honest message.
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Browser Google sign-in isn't set up yet — the app needs the Firebase iOS client ID (see README, 'Google sign-in setup'). Try the in-app Google sign-in instead."
        case .cancelled:
            return "Google sign-in was cancelled."
        case .failed(let message):
            return message
        }
    }
}

enum GoogleSignInService {

    /// Run the browser Google sign-in (ASWebAuthenticationSession +
    /// PKCE + signInWithIdp). Returns the Firebase sign-in, with
    /// the refresh token SSO needs. Throws
    /// GoogleSignInFallbackError.
    static func signInWithBrowser() async throws -> FirebaseSignInResult {
        guard let clientID = Config.googleIOSOAuthClientID.nilIfEmpty,
              let scheme = Config.googleRedirectScheme else {
            throw GoogleSignInFallbackError.notConfigured
        }
        let redirectURI = "\(scheme):/oauth2redirect"
        let verifier = randomURLSafeString(length: 64)
        let challenge = codeChallenge(for: verifier)
        let state = randomURLSafeString(length: 32)

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        guard let authURL = components.url else {
            throw GoogleSignInFallbackError.failed("Couldn't start Google sign-in — try again.")
        }

        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: scheme) { url, error in
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: GoogleSignInFallbackError.cancelled)
                    return
                }
                if let error {
                    continuation.resume(throwing: GoogleSignInFallbackError.failed(
                        "Couldn't open Google sign-in — check your connection and try again. (\(error.localizedDescription))"))
                    return
                }
                guard let url else {
                    continuation.resume(throwing: GoogleSignInFallbackError.failed(
                        "Google sign-in didn't come back — try again."))
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = SharedAuthContextProvider.shared
            session.prefersEphemeralWebBrowserSession = false
            guard session.start() else {
                continuation.resume(throwing: GoogleSignInFallbackError.failed(
                    "Couldn't open Google sign-in — try again."))
            }
        }

        // The callback must carry the same state we sent, and a code.
        guard let callbackComponents = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              callbackComponents.queryItems?.first(where: { $0.name == "state" })?.value == state,
              let code = callbackComponents.queryItems?.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else {
            throw GoogleSignInFallbackError.failed("Google sign-in didn't come back properly — try again.")
        }

        // Trade the code for Google tokens (PKCE: the verifier
        // proves this app started the flow).
        let googleIdToken = try await exchangeCodeForIdToken(
            code: code, clientID: clientID, redirectURI: redirectURI, verifier: verifier)

        // Trade the Google id_token for a Firebase sign-in.
        return try await FirebaseAuthService.signInWithGoogleIdToken(googleIdToken)
    }

    // MARK: - OAuth helpers

    private static func exchangeCodeForIdToken(code: String, clientID: String, redirectURI: String, verifier: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let fields: [(String, String)] = [
            ("code", code),
            ("client_id", clientID),
            ("code_verifier", verifier),
            ("redirect_uri", redirectURI),
            ("grant_type", "authorization_code"),
        ]
        let body = fields.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value)"
        }.joined(separator: "&")
        request.httpBody = body.data(using: .utf8)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession(configuration: config).data(for: request)
        } catch {
            throw GoogleSignInFallbackError.failed("Couldn't reach Google to finish signing in — check your connection and try again.")
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idToken = json["id_token"] as? String, !idToken.isEmpty else {
            throw GoogleSignInFallbackError.failed("Google signed in, but Blox couldn't use it — try again.")
        }
        return idToken
    }

    /// PKCE code challenge: BASE64URL(SHA256(verifier)).
    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// A random URL-safe string for the PKCE verifier and the OAuth
    /// state parameter.
    static func randomURLSafeString(length: Int) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }
}

/// The presentation anchor for ASWebAuthenticationSession: the
/// key window. Kept shared so the sheet always has an anchor.
private final class SharedAuthContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = SharedAuthContextProvider()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let window = scene.windows.first(where: { $0.isKeyWindow }) { return window }
        }
        return ASPresentationAnchor()
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
