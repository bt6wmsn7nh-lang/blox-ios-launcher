// Blox Launcher for iOS — Firebase auth over the public REST APIs.
//
// A line-for-line Swift port of the PC launcher's auth.js (v2.3)
// plus update.js's version helpers. No Firebase iOS SDK: plain
// URLSession, so the build stays light and the logic matches the PC
// launcher exactly. Same project (blox-b273c), same endpoints:
//   * Identity Toolkit — email/password sign-in, Google IdP sign-in
//   * Firestore REST — profiles/{uid}.username
//   * Secure Token — refresh-token exchange (the same endpoint the
//     Firebase SDK itself uses when it refreshes)
//
// Rules that come straight from auth.js and must not drift:
//   * The ID token is used once, at sign-in, to read the profile —
//     it is never stored (it expires after an hour anyway).
//   * The refresh token is the long-lived credential. It lives ONLY
//     in the Keychain, is never logged, and sign-out deletes it.
//   * A rotated refresh token from an exchange must be persisted
//     in place of the old one, or the next Play uses a dead token.
//   * The password is never stored anywhere.
import Foundation

/// What the Firebase SDK stored in localStorage for a signed-in
/// user — the value the Google sign-in sheet polls for, and what
/// the SSO injection rebuilds. Mirrors auth.js parseStoredAuthUser.
struct ParsedAuthUser {
    var uid: String
    var email: String?
    var displayName: String?
    var idToken: String
    var refreshToken: String?
    var photoURL: String?
    var emailVerified: Bool
    var providerData: [[String: String?]]?
    var createdAt: String?
    var lastLoginAt: String?
}

/// The result of an email/password or Google IdP sign-in.
struct FirebaseSignInResult {
    var uid: String
    var email: String
    var displayName: String
    var idToken: String
    var refreshToken: String
    var photoURL: String?
    var emailVerified: Bool
    var providerData: [[String: String?]]?
    var createdAt: String?
    var lastLoginAt: String?
}

/// The result of a refresh-token exchange. Mirrors
/// auth.js exchangeRefreshToken.
struct TokenExchange {
    var idToken: String
    var refreshToken: String
    var expiresIn: Int
    var userId: String
}

enum AuthExchangeError: Error {
    /// The saved sign-in is dead (TOKEN_EXPIRED /
    /// INVALID_REFRESH_TOKEN / USER_DISABLED / INVALID_GRANT) —
    /// only a fresh sign-in fixes it. Mirrors auth.js err.code
    /// 'revoked'.
    case revoked(String)
    /// Timeout, unreachable host, anything transient.
    case network(String)
}

enum FirebaseAuthService {

    // MARK: - Endpoints

    private static var identityBase: String { "https://identitytoolkit.googleapis.com" }
    private static var firestoreBase: String { "https://firestore.googleapis.com" }
    private static var secureTokenBase: String { "https://securetoken.googleapis.com" }

    private static func session(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 5
        return URLSession(configuration: config)
    }

    private static func postJSON(url: URL, body: [String: Any], timeout: TimeInterval) async throws -> (Int, [String: Any]) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session(timeout: timeout).data(for: request)
        } catch {
            throw AuthExchangeError.network("Couldn't reach Blox — check your connection and try again.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        return (status, json)
    }

    private static func errorMessage(from json: [String: Any]) -> String {
        let error = json["error"] as? [String: Any]
        return error?["message"] as? String ?? ""
    }

    // MARK: - Sign-in errors, in the user's words (auth.js mapSignInError)

    /// A wrong password or an unknown email both say the same honest
    /// thing — the same as the Blox page's own login. Firebase
    /// deliberately does not say which half was wrong.
    static func mapSignInError(_ code: String) -> String {
        switch code {
        case "INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD":
            return "Email or password doesn't match. New here? Create a Blox account."
        case "INVALID_EMAIL":
            return "Enter a valid email address."
        case "USER_DISABLED":
            return "This account is disabled."
        case "TOO_MANY_ATTEMPTS_TRY_LATER":
            return "Too many tries — wait a bit and try again."
        default:
            return "Couldn't sign in — check your connection and try again."
        }
    }

    // MARK: - Email/password sign-in (auth.js signInWithEmail)

    /// Resolves a FirebaseSignInResult or throws an Error with an
    /// honest message. A wrong password errors immediately (the
    /// REST call answers at once) — there is no silent hang.
    static func signInWithEmail(email: String, password: String) async throws -> FirebaseSignInResult {
        let url = URL(string: "\(identityBase)/v1/accounts:signInWithPassword?key=\(Config.firebaseAPIKey)")!
        let (status, json) = try await postJSON(
            url: url,
            body: ["email": email, "password": password, "returnSecureToken": true],
            timeout: 15
        )
        guard status == 200 else {
            throw NSError(domain: "BloxLauncher.Auth", code: status,
                          userInfo: [NSLocalizedDescriptionKey: mapSignInError(errorMessage(from: json))])
        }
        guard let uid = json["localId"] as? String, !uid.isEmpty,
              let idToken = json["idToken"] as? String, !idToken.isEmpty else {
            throw NSError(domain: "BloxLauncher.Auth", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Couldn't sign in — the reply from Blox was missing your account. Try again."])
        }
        return FirebaseSignInResult(
            uid: uid,
            email: json["email"] as? String ?? email,
            displayName: json["displayName"] as? String ?? "",
            idToken: idToken,
            // The REST reply also carries the long-lived refresh
            // token (returnSecureToken: true). v2.3 keeps it — it is
            // what signs the game in at Play. The caller saves it
            // in the Keychain; it is never logged.
            refreshToken: json["refreshToken"] as? String ?? "",
            photoURL: json["photoUrl"] as? String,
            emailVerified: false,
            providerData: nil,
            createdAt: nil,
            lastLoginAt: nil
        )
    }

    // MARK: - Google IdP sign-in (signInWithIdp REST)
    //
    // Used by the ASWebAuthenticationSession fallback (see
    // GoogleSignInService): after Google returns an id_token, this
    // trades it for a Firebase sign-in — the same REST endpoint the
    // Firebase SDK's signInWithCredential(GoogleAuthProvider)
    // calls under the hood.

    static func signInWithGoogleIdToken(_ googleIdToken: String) async throws -> FirebaseSignInResult {
        let url = URL(string: "\(identityBase)/v1/accounts:signInWithIdp?key=\(Config.firebaseAPIKey)")!
        let (status, json) = try await postJSON(
            url: url,
            body: [
                "postBody": "id_token=\(googleIdToken)&providerId=google.com",
                "requestUri": "http://localhost",
                "returnSecureToken": true,
            ],
            timeout: 15
        )
        guard status == 200 else {
            throw NSError(domain: "BloxLauncher.Auth", code: status,
                          userInfo: [NSLocalizedDescriptionKey: mapSignInError(errorMessage(from: json))])
        }
        guard let uid = json["localId"] as? String, !uid.isEmpty,
              let idToken = json["idToken"] as? String, !idToken.isEmpty else {
            throw NSError(domain: "BloxLauncher.Auth", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Couldn't sign in — the reply from Blox was missing your account. Try again."])
        }
        let providerData = (json["providerUserInfo"] as? [[String: Any]])?.map { entry -> [String: String?] in
            [
                "providerId": entry["providerId"] as? String,
                "uid": entry["federatedId"] as? String,
                "displayName": entry["displayName"] as? String,
                "email": entry["email"] as? String,
                "phoneNumber": entry["phoneNumber"] as? String,
                "photoURL": entry["photoUrl"] as? String,
            ]
        }
        return FirebaseSignInResult(
            uid: uid,
            email: json["email"] as? String ?? "",
            displayName: json["displayName"] as? String ?? "",
            idToken: idToken,
            refreshToken: json["refreshToken"] as? String ?? "",
            photoURL: json["photoUrl"] as? String,
            emailVerified: (json["emailVerified"] as? Bool) ?? false,
            providerData: providerData,
            createdAt: nil,
            lastLoginAt: nil
        )
    }

    // MARK: - Profile username (auth.js fetchProfileUsername)

    /// The Blox username from the user's Firestore profile doc.
    /// Returns nil when there is no profile yet, the read is
    /// refused, or the network fails. Nil is never an error here —
    /// the caller falls back to the Firebase displayName.
    static func fetchProfileUsername(uid: String, idToken: String?) async -> String? {
        guard !uid.isEmpty else { return nil }
        let encoded = uid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? uid
        guard let url = URL(string: "\(firestoreBase)/v1/projects/\(Config.firebaseProjectID)/databases/(default)/documents/profiles/\(encoded)") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        if let idToken, !idToken.isEmpty {
            request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await session(timeout: 15).data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let fields = json["fields"] as? [String: Any],
                  let nameField = fields["username"] as? [String: Any],
                  let name = nameField["stringValue"] as? String,
                  !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return name.trimmingCharacters(in: .whitespaces)
        } catch {
            return nil
        }
    }

    /// The name the launcher shows, in priority order: the Blox
    /// profile username, then the Firebase displayName, then the
    /// email address (so the top bar never shows blank).
    static func resolveUsername(profileUsername: String?, displayName: String?, email: String?) -> String {
        if let name = profileUsername?.trimmingCharacters(in: .whitespaces), !name.isEmpty { return name }
        if let name = displayName?.trimmingCharacters(in: .whitespaces), !name.isEmpty { return name }
        if let mail = email?.trimmingCharacters(in: .whitespaces), !mail.isEmpty { return mail }
        return "Blox player"
    }

    // MARK: - Parse the SDK's stored user (auth.js parseStoredAuthUser)

    /// Parse the JSON the Firebase JS SDK stores in localStorage
    /// for the signed-in user (the shape the Google sign-in sheet
    /// polls for). Returns nil when the value is missing,
    /// half-written, or has no usable uid/token.
    static func parseStoredAuthUser(_ raw: String?) -> ParsedAuthUser? {
        guard let raw, !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let uid = json["uid"] as? String, !uid.isEmpty,
              let stm = json["stsTokenManager"] as? [String: Any],
              let idToken = stm["accessToken"] as? String, !idToken.isEmpty else {
            return nil
        }
        let providerData = (json["providerData"] as? [[String: Any]])?.map { entry -> [String: String?] in
            [
                "providerId": entry["providerId"] as? String,
                "uid": entry["uid"] as? String,
                "displayName": entry["displayName"] as? String,
                "email": entry["email"] as? String,
                "phoneNumber": entry["phoneNumber"] as? String,
                "photoURL": entry["photoURL"] as? String,
            ]
        }
        return ParsedAuthUser(
            uid: uid,
            email: json["email"] as? String,
            displayName: json["displayName"] as? String,
            idToken: idToken,
            refreshToken: stm["refreshToken"] as? String,
            photoURL: json["photoURL"] as? String,
            emailVerified: (json["emailVerified"] as? Bool) ?? false,
            providerData: providerData,
            createdAt: json["createdAt"] as? String,
            lastLoginAt: json["lastLoginAt"] as? String
        )
    }

    // MARK: - Refresh-token exchange (auth.js exchangeRefreshToken)

    /// Exchange a refresh token for a fresh ID token (the same
    /// endpoint the Firebase SDK itself uses when it refreshes:
    /// POST securetoken.googleapis.com/v1/token,
    /// grant_type=refresh_token, form-encoded, 10 s timeout).
    /// The reply may carry a ROTATED refresh token — the caller
    /// must persist it in place of the old one.
    static func exchangeRefreshToken(_ refreshToken: String) async throws -> TokenExchange {
        let url = URL(string: "\(secureTokenBase)/v1/token?key=\(Config.firebaseAPIKey)")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "grant_type=refresh_token&refresh_token=\(refreshToken.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? refreshToken)"
        request.httpBody = body.data(using: .utf8)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session(timeout: 10).data(for: request)
        } catch {
            throw AuthExchangeError.network("Couldn't refresh your sign-in — check your connection and try again.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard status == 200 else {
            let code = errorMessage(from: json)
            // These mean the saved sign-in is dead — a fresh sign-in
            // is the only fix. Anything else is transient.
            if code == "TOKEN_EXPIRED" || code == "INVALID_REFRESH_TOKEN"
                || code == "USER_DISABLED" || code == "INVALID_GRANT" {
                throw AuthExchangeError.revoked("Your saved sign-in no longer works — sign in again.")
            }
            throw AuthExchangeError.network("Couldn't refresh your sign-in — check your connection and try again.")
        }
        guard let accessToken = json["access_token"] as? String, !accessToken.isEmpty else {
            throw AuthExchangeError.network("Couldn't refresh your sign-in — the reply was missing your sign-in. Try again.")
        }
        return TokenExchange(
            idToken: accessToken,
            refreshToken: (json["refresh_token"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? refreshToken,
            expiresIn: Int(json["expires_in"] as? String ?? "3600") ?? 3600,
            userId: json["user_id"] as? String ?? ""
        )
    }

    // MARK: - Build the SDK localStorage user JSON (auth.js buildAuthUserJSON)

    /// Build the exact localStorage JSON the Firebase JS SDK
    /// v10.12.2 compat persists for a signed-in user — the value
    /// the game view's SSO script writes under
    /// firebase:authUser:<apiKey>:[DEFAULT] before the page's
    /// scripts run, so the page's SDK restores the session at init.
    ///
    /// The SDK's UserImpl._fromJSON REQUIRES: uid (a non-empty
    /// string), stsTokenManager present, emailVerified + isAnonymous
    /// booleans. expirationTime is a number of ms since the epoch
    /// and must be in the future, or the SDK treats the token as
    /// expired and tries to refresh it at once. providerData
    /// mirrors the SDK's own shape. Optional string fields are
    /// null when absent (the SDK converts nulls); createdAt /
    /// lastLoginAt are omitted when absent (the JS version leaves
    /// them `undefined`, which JSON.stringify drops).
    /// Throws when uid / accessToken / refreshToken are missing —
    /// a half-built user would be dropped silently by the SDK.
    static func buildAuthUserJSON(record: RefreshTokenRecord, accessToken: String, expiresInSec: Int) throws -> String {
        guard !record.uid.isEmpty else {
            throw NSError(domain: "BloxLauncher.Auth", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot build a Blox sign-in: no account id."])
        }
        guard !accessToken.isEmpty else {
            throw NSError(domain: "BloxLauncher.Auth", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot build a Blox sign-in: no fresh sign-in token."])
        }
        guard !record.refreshToken.isEmpty else {
            throw NSError(domain: "BloxLauncher.Auth", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot build a Blox sign-in: no saved sign-in to keep."])
        }
        let nowMs = Int(Date().timeIntervalSince1970 * 1000)
        let expires = expiresInSec > 0 ? expiresInSec : 3600
        let providerId = record.providerId.isEmpty ? "password" : record.providerId

        // A JS `null` for a missing string field: the SDK converts
        // nulls, so null is safe here (same as the JS version).
        func jsString(_ value: String?) -> Any { value ?? NSNull() }

        func providerEntry(_ dict: [String: String?]) -> [String: Any] {
            [
                "providerId": jsString(dict["providerId"] ?? nil),
                "uid": jsString(dict["uid"] ?? nil),
                "displayName": jsString(dict["displayName"] ?? nil),
                "email": jsString(dict["email"] ?? nil),
                "phoneNumber": jsString(dict["phoneNumber"] ?? nil),
                "photoURL": jsString(dict["photoURL"] ?? nil),
            ]
        }

        let providerData: [[String: Any]]
        if let stored = record.providerData, !stored.isEmpty {
            providerData = stored.map(providerEntry)
        } else {
            providerData = [[
                "providerId": providerId,
                "uid": !record.email.isEmpty ? record.email : record.uid,
                "displayName": record.displayName.isEmpty ? NSNull() : record.displayName,
                "email": record.email.isEmpty ? NSNull() : record.email,
                "phoneNumber": NSNull(),
                "photoURL": record.photoURL ?? NSNull(),
            ]]
        }

        var user: [String: Any] = [
            "uid": record.uid,
            "email": record.email.isEmpty ? NSNull() : record.email,
            "emailVerified": record.emailVerified,
            "displayName": record.displayName.isEmpty ? NSNull() : record.displayName,
            "photoURL": record.photoURL ?? NSNull(),
            "phoneNumber": NSNull(),
            "isAnonymous": false,
            "providerData": providerData,
            "stsTokenManager": [
                "apiKey": Config.firebaseAPIKey,
                "refreshToken": record.refreshToken,
                "accessToken": accessToken,
                "expirationTime": nowMs + expires * 1000,
            ] as [String: Any],
            "apiKey": Config.firebaseAPIKey,
            "appName": "[DEFAULT]",
        ]
        if let createdAt = record.createdAt { user["createdAt"] = createdAt }
        if let lastLoginAt = record.lastLoginAt { user["lastLoginAt"] = lastLoginAt }

        let data = try JSONSerialization.data(withJSONObject: user, options: [])
        guard let json = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "BloxLauncher.Auth", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot build a Blox sign-in: could not encode the sign-in."])
        }
        return json
    }

    // MARK: - Version helpers (update.js parseVersion/compareVersions/formatBytes)

    /// The Blox version inside a page's HTML: the BLOX_VERSION
    /// constant first ("V1.10" since Dec 11, 2026; older pages
    /// "2026-11-30.109"), then footer fallbacks for both formats.
    static func parseVersion(_ html: String) -> String? {
        let patterns = [
            #"BLOX_VERSION\s*=\s*"([^"]+)""#,
            #"(V\d+\.\d+)"#,
            #"v(2026-\d\d-\d\d\.\d+)"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: html) else { continue }
            return String(html[range])
        }
        return nil
    }

    /// Compare versions numerically: the prefix first, then the
    /// build number ("2026-11-30.9" < "2026-11-30.86", and
    /// "V1.9" < "V1.10" — a plain string compare gets both
    /// backwards). Any "V…" version is newer than any old
    /// date-format version ("V" sorts after "2026-…"), which is
    /// correct: V1.10 replaced v2026-11-30.109.
    static func compareVersions(_ a: String?, _ b: String?) -> Int {
        if a == b { return 0 }
        guard let a else { return -1 }
        guard let b else { return 1 }
        let partsA = a.split(separator: ".", omittingEmptySubsequences: false)
        let partsB = b.split(separator: ".", omittingEmptySubsequences: false)
        let dateA = partsA.first.map(String.init) ?? ""
        let dateB = partsB.first.map(String.init) ?? ""
        if dateA < dateB { return -1 }
        if dateA > dateB { return 1 }
        let buildA = partsA.count > 1 ? Int(partsA[1]) ?? 0 : 0
        let buildB = partsB.count > 1 ? Int(partsB[1]) ?? 0 : 0
        if buildA < buildB { return -1 }
        if buildA > buildB { return 1 }
        return 0
    }

    /// Human-readable bytes. Nil for nil/negative — the caller says
    /// "unknown" honestly instead of inventing a number.
    static func formatBytes(_ n: Int?) -> String? {
        guard let n, n >= 0 else { return nil }
        if n < 1024 { return "\(n) B" }
        if n < 1024 * 1024 { return String(format: "%.1f KB", Double(n) / 1024) }
        return String(format: "%.1f MB", Double(n) / (1024 * 1024))
    }
}
