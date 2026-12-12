// Blox Launcher for iOS — shared models.
//
// These mirror the PC launcher v2.2/v2.3 data shapes exactly:
// the launcher session is only {uid, username, email, signedInAt}
// (auth.js saveSession/loadSession), and the SSO record is the
// refresh token plus the non-secret profile facts needed to rebuild
// the Firebase SDK's localStorage user JSON at Play (auth.js
// saveRefreshToken/loadRefreshToken). The password is never in any
// of these. The refresh token lives in the Keychain (see
// KeychainService); the session lives in Application Support as
// JSON (see SessionStore) — the iOS equivalents of the PC
// launcher's userData files.
import Foundation

/// The launcher's saved sign-in: the verified identity, nothing
/// more. Persisted in Application Support until Sign out.
struct LauncherSession: Codable, Equatable {
    var uid: String
    var username: String
    var email: String
    var signedInAt: TimeInterval // seconds since 1970

    var isValid: Bool { !uid.isEmpty && !username.isEmpty }
}

/// The long-lived Firebase refresh token + the profile facts SSO
/// needs. Persisted in the Keychain (never in a file, never logged).
/// Mirrors auth.js's token record field for field.
struct RefreshTokenRecord: Codable, Equatable {
    var refreshToken: String
    var uid: String
    var email: String
    var displayName: String
    var photoURL: String?
    var emailVerified: Bool
    /// e.g. "password" or "google.com" — becomes providerData's
    /// providerId when rebuilding the SDK user JSON.
    var providerId: String
    /// Firebase providerData array, as stored by the SDK.
    var providerData: [[String: String?]]?
    var createdAt: String?
    var lastLoginAt: String?
    var savedAt: TimeInterval

    var isValid: Bool { !refreshToken.isEmpty && !uid.isEmpty }
}

/// Which Blox copy the launcher has, and what it can do.
/// Mirrors the PC launcher's baseStatus() shape.
enum BloxInstallState: Equatable {
    /// Nothing downloaded yet — PLAY is disabled.
    case notInstalled(downloadSize: Int?)
    /// A copy is on disk and it is the latest version.
    case upToDate(installedVersion: String, installedSize: Int)
    /// A copy is on disk but a newer version is online.
    case updateAvailable(installedVersion: String, installedSize: Int, liveVersion: String, downloadSize: Int?)
    /// The live version could not be read (offline). The installed
    /// copy still plays.
    case offline(installedVersion: String?, installedSize: Int?)

    var installedVersion: String? {
        switch self {
        case .notInstalled: return nil
        case .upToDate(let v, _): return v
        case .updateAvailable(let v, _, _, _): return v
        case .offline(let v, _): return v
        }
    }

    var installedSize: Int? {
        switch self {
        case .notInstalled: return nil
        case .upToDate(_, let s): return s
        case .updateAvailable(_, let s, _, _): return s
        case .offline(_, let s): return s
        }
    }

    var canPlay: Bool {
        // A copy has to actually be on disk — including the
        // offline case, where there may be no copy at all.
        installedVersion != nil
    }
}

/// One line of launcher status, shown under the Blox card.
/// Mirrors the PC launcher's status messages (type/message/action).
struct LauncherStatus: Equatable {
    var message: String
    /// "idle" | "checking" | "downloading" | "done" | "error" | "offline"
    var kind: String
    /// Download progress 0...100, or nil when not downloading.
    var percent: Int?
    /// Bytes received while downloading, or nil.
    var received: Int?

    static let starting = LauncherStatus(message: "Starting…", kind: "idle", percent: nil, received: nil)
}

/// The outcome of preparing SSO for a Play, mirroring PC v2.3
/// prepareGameSSO() outcomes exactly.
enum SSOOutcome: Equatable {
    /// The SSO payload is ready; the game opens as the launcher account.
    case signedIn
    /// No refresh token on file (e.g. a session from before SSO):
    /// the game opens signed out, honestly.
    case noToken
    /// Offline / timeout / transient failure: the game still opens
    /// (the downloaded copy works offline), signed out.
    case exchangeFailed
    /// The saved sign-in is dead (token expired/revoked, account
    /// disabled): the token is cleared, the user is asked to sign
    /// in again. The game still opens, signed out.
    case revoked
}

/// A download in flight, for the progress bar.
struct DownloadProgress: Equatable {
    var received: Int
    var total: Int?
    var percent: Int {
        guard let total, total > 0 else { return 0 }
        return min(100, Int((Double(received) / Double(total) * 100).rounded()))
    }
}
