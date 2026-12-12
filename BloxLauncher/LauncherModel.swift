// Blox Launcher for iOS — the launcher's state and actions.
//
// The iOS equivalent of the PC launcher's main.js: the login gate,
// the library state, download / play / update / uninstall, and
// single sign-on at Play (v2.3). The launcher window on PC is a
// SwiftUI view here; the game window is a full-screen sheet with
// a WKWebView.
//
// Rules carried over from main.js:
//   * PLAY / DOWNLOAD / Check / Uninstall refuse while signed out
//     — the whole launcher is behind the login, not just the
//     library view.
//   * SSO applies at window creation only: the game sheet's
//     WKWebView is created fresh each time it opens, so a new Play
//     re-signs-in; a sheet that is already open keeps whatever
//     sign-in it already has.
//   * A failed SSO exchange NEVER blocks Play: the game still
//     opens, signed out, with an honest status line.
//   * The SSO payload lives in memory only, is used once, and is
//     cleared when the game sheet closes (or after 60 s).
//   * Sign-out deletes the session AND the refresh token —
//     otherwise Play after sign-out would silently re-sign-in.
import Foundation
import SwiftUI

@MainActor
final class LauncherModel: ObservableObject {

    // MARK: - Published state

    /// The launcher session (nil = signed out, login screen shows).
    @Published private(set) var session: LauncherSession?
    /// What Blox copy is on disk and what the launcher can do.
    @Published private(set) var installState: BloxInstallState = .notInstalled(downloadSize: nil)
    /// The live Blox version, when it could be read.
    @Published private(set) var liveVersion: String?
    /// The one-line status under the Blox card.
    @Published private(set) var status: LauncherStatus = .starting
    /// Download progress 0...100 while downloading.
    @Published private(set) var downloadProgress: DownloadProgress?
    @Published private(set) var isChecking = false
    @Published private(set) var isDownloading = false

    /// The game sheet: what it loads, and the one-time SSO payload.
    @Published var gameTarget: GameTarget?

    /// The local server. Started lazily at Play; stopped never
    /// (it costs nothing idle, and the game may re-open).
    let localServer = LocalWebServer()

    var isSignedIn: Bool { session != nil }

    // MARK: - What the game sheet loads

    /// The game sheet loads either the downloaded copy (from the
    /// local server, with SSO) or the live site (create-account
    /// flow, no SSO).
    struct GameTarget: Identifiable, Equatable {
        var id: String { url.absoluteString }
        var url: URL
        /// The one-time SSO JSON for this Play, or nil for a
        /// signed-out Play. In memory only, cleared on dismiss.
        var ssoPayload: String?
        var title: String
    }

    init() {
        session = SessionStore.loadSession()
    }

    // MARK: - Sign-in (main.js handleSignIn / handleGoogleDone)

    /// Email/password against the real Blox Firebase project.
    /// Returns the username on success, or an honest error message.
    func signIn(email: String, password: String) async -> Result<String, String> {
        let cleanEmail = email.trimmingCharacters(in: .whitespaces)
        guard cleanEmail.contains("@"), cleanEmail.contains(".") else {
            return .failure("Enter a valid email address.")
        }
        guard password.count >= 6 else {
            return .failure("Password needs at least 6 characters.")
        }
        do {
            let user = try await FirebaseAuthService.signInWithEmail(email: cleanEmail, password: password)
            return await finishSignIn(
                uid: user.uid, email: user.email, displayName: user.displayName, idToken: user.idToken,
                refreshToken: user.refreshToken.isEmpty ? nil : user.refreshToken,
                photoURL: user.photoURL, emailVerified: user.emailVerified,
                providerId: "password", providerData: user.providerData,
                createdAt: user.createdAt, lastLoginAt: user.lastLoginAt
            )
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    /// Finish a sign-in from the Google sheet (the site's stored
    /// Firebase session). The ID token is used once, here, to read
    /// the Blox username — it is never stored.
    func signInWithGoogle(_ parsed: ParsedAuthUser) async -> Result<String, String> {
        await finishSignIn(
            uid: parsed.uid, email: parsed.email ?? "", displayName: parsed.displayName ?? "",
            idToken: parsed.idToken,
            refreshToken: parsed.refreshToken,
            photoURL: parsed.photoURL, emailVerified: parsed.emailVerified,
            providerId: "google.com", providerData: parsed.providerData,
            createdAt: parsed.createdAt, lastLoginAt: parsed.lastLoginAt
        )
    }

    /// Finish a sign-in from the browser fallback (a Firebase
    /// sign-in result, already complete).
    func signInWithBrowserResult(_ result: FirebaseSignInResult) async -> Result<String, String> {
        await finishSignIn(
            uid: result.uid, email: result.email, displayName: result.displayName, idToken: result.idToken,
            refreshToken: result.refreshToken.isEmpty ? nil : result.refreshToken,
            photoURL: result.photoURL, emailVerified: result.emailVerified,
            providerId: "google.com", providerData: result.providerData,
            createdAt: result.createdAt, lastLoginAt: result.lastLoginAt
        )
    }

    /// Shared tail of every sign-in path: resolve the Blox
    /// username, save the session, save the refresh token (when
    /// the sign-in carried one), refresh the library.
    private func finishSignIn(uid: String, email: String, displayName: String, idToken: String,
                              refreshToken: String?, photoURL: String?, emailVerified: Bool,
                              providerId: String, providerData: [[String: String?]]?,
                              createdAt: String?, lastLoginAt: String?) async -> Result<String, String> {
        let profileName = await FirebaseAuthService.fetchProfileUsername(uid: uid, idToken: idToken)
        let username = FirebaseAuthService.resolveUsername(
            profileUsername: profileName, displayName: displayName, email: email)
        let newSession = LauncherSession(uid: uid, username: username, email: email, signedInAt: Date().timeIntervalSince1970)
        session = newSession
        SessionStore.saveSession(newSession)
        // Single sign-on: keep the refresh token so a later Play
        // can open Blox already signed in. The password is NOT kept.
        if let refreshToken, !refreshToken.isEmpty {
            KeychainService.saveRefreshToken(RefreshTokenRecord(
                refreshToken: refreshToken, uid: uid, email: email,
                displayName: displayName, photoURL: photoURL, emailVerified: emailVerified,
                providerId: providerId, providerData: providerData,
                createdAt: createdAt, lastLoginAt: lastLoginAt, savedAt: Date().timeIntervalSince1970
            ))
        }
        await checkForUpdates()
        return .success(username)
    }

    /// Sign out: delete the session AND the refresh token, clear
    /// the one-time SSO payload, back to the login screen.
    func signOut() {
        session = nil
        SessionStore.clearSession()
        KeychainService.deleteRefreshToken()
        gameTarget = nil
    }

    // MARK: - Update check (main.js checkForUpdates)

    func checkForUpdates() async {
        guard isSignedIn else { return }
        guard !isChecking else { return }
        isChecking = true
        status = LauncherStatus(message: "Checking for updates…", kind: "checking", percent: nil, received: nil)
        let (state, live) = await BloxStore.checkForUpdates()
        installState = state
        liveVersion = live
        switch state {
        case .notInstalled(let size):
            let sizeTxt = size.flatMap(FirebaseAuthService.formatBytes).map { " — \($0)" } ?? ""
            status = LauncherStatus(message: "Blox isn't downloaded yet\(sizeTxt).", kind: "idle", percent: nil, received: nil)
        case .upToDate:
            status = LauncherStatus(message: "You have the latest version.", kind: "done", percent: nil, received: nil)
        case .updateAvailable(_, _, let liveVersion, _):
            status = LauncherStatus(message: "Blox \(liveVersion) is out — updating…", kind: "checking", percent: nil, received: nil)
            isChecking = false
            await download()
            return
        case .offline(let installed, _):
            status = LauncherStatus(
                message: installed != nil
                    ? "Couldn't check for updates — playing the downloaded version."
                    : "Couldn't reach Blox and it isn't downloaded yet. Check your connection and try again.",
                kind: "offline", percent: nil, received: nil)
        }
        isChecking = false
    }

    // MARK: - Download (main.js startDownload)

    /// Download Blox (fresh install or update). Returns true on
    /// success. A failed download leaves the previous good copy
    /// untouched and says so honestly.
    @discardableResult
    func download() async -> Bool {
        guard isSignedIn, !isDownloading else { return false }
        isDownloading = true
        downloadProgress = DownloadProgress(received: 0, total: nil)
        let hadCopy = BloxStore.isInstalled
        let live = liveVersion ?? (try? await BloxStore.fetchLiveVersion())
        if let live { liveVersion = live }
        guard live != nil else {
            status = LauncherStatus(
                message: hadCopy
                    ? "Couldn't reach Blox to check for the download — playing the downloaded version."
                    : "Couldn't reach Blox — check your connection and try again.",
                kind: "error", percent: nil, received: nil)
            isDownloading = false
            downloadProgress = nil
            return false
        }
        let verb = hadCopy ? "Updating Blox " : "Downloading Blox "
        status = LauncherStatus(message: "\(verb)\(live!)…", kind: "downloading", percent: 0, received: 0)
        do {
            let stats = try await BloxStore.downloadPage { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    self.downloadProgress = progress
                    let sizeTxt = progress.total.flatMap(FirebaseAuthService.formatBytes)
                        .map { " · \(FirebaseAuthService.formatBytes(progress.received) ?? "?") of \($0)" } ?? ""
                    self.status = LauncherStatus(
                        message: "\(verb)\(live!) — \(progress.percent)%\(sizeTxt)",
                        kind: "downloading", percent: progress.percent, received: progress.received)
                }
            }
            let after = BloxStore.installedVersion() ?? live!
            let sizeNote = stats.total.map { _ in " (\(FirebaseAuthService.formatBytes(stats.received) ?? "?") downloaded)" } ?? ""
            status = LauncherStatus(message: "Blox \(after) downloaded\(sizeNote) — ready to play.",
                                    kind: "done", percent: 100, received: stats.received)
            downloadProgress = nil
            isDownloading = false
            await refreshInstalledState()
            return true
        } catch {
            status = LauncherStatus(
                message: hadCopy
                    ? "Download failed — playing the downloaded version."
                    : "Download failed and Blox still isn't installed. Check your connection and try again.",
                kind: "error", percent: nil, received: nil)
            downloadProgress = nil
            isDownloading = false
            return false
        }
    }

    // MARK: - Uninstall (main.js uninstallBlox)

    /// Delete ONLY the downloaded copy. The account is saved
    /// online, so this never touches the account or its progress.
    /// The view asks first (its own confirm dialog).
    func uninstall() {
        guard isSignedIn, !isDownloading, BloxStore.isInstalled else { return }
        let freed = BloxStore.uninstallDownloadedPage()
        if let freed {
            let freedTxt = FirebaseAuthService.formatBytes(freed).map { " — \($0) freed." } ?? "."
            status = LauncherStatus(message: "Blox uninstalled\(freedTxt)", kind: "done", percent: nil, received: nil)
        } else {
            status = LauncherStatus(message: "Couldn't uninstall Blox — the downloaded file is still there. Try again.",
                                    kind: "error", percent: nil, received: nil)
            return
        }
        Task { await refreshInstalledState() }
    }

    // MARK: - Play + SSO (main.js openGameWindow / prepareGameSSO)

    /// Open the game. Exchanges the saved refresh token for a
    /// fresh ID token and builds the one-time SSO payload first —
    /// a failed exchange NEVER blocks Play: the game still opens,
    /// signed out, with an honest status line.
    func play() async {
        guard isSignedIn, BloxStore.isInstalled else { return }
        // Already open — the sheet keeps its own sign-in (SSO
        // applies at window creation only). Say so honestly.
        if gameTarget != nil {
            status = LauncherStatus(
                message: "Blox is already open — it keeps its own sign-in. Close the game and press Play again to open it as \(session?.username ?? "your launcher account").",
                kind: "done", percent: nil, received: nil)
            return
        }
        status = LauncherStatus(message: "Signing you in to Blox…", kind: "checking", percent: nil, received: nil)
        let (outcome, payload) = await prepareGameSSO()
        do {
            let baseURL = try await localServer.start()
            gameTarget = GameTarget(url: baseURL, ssoPayload: payload, title: "Blox")
        } catch {
            status = LauncherStatus(message: "Couldn't start Blox on this iPhone — try again.",
                                    kind: "error", percent: nil, received: nil)
            return
        }
        status = LauncherStatus(message: ssoStatusMessage(outcome), kind: "done", percent: nil, received: nil)
        // Safety: never let a one-time payload linger in memory.
        // The game view clears it on dismiss; this is the backstop.
        if payload != nil {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 60 * 1_000_000_000)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if self.gameTarget?.ssoPayload != nil {
                        self.gameTarget?.ssoPayload = nil
                    }
                }
            }
        }
    }

    /// "Create a Blox account": open the live Blox site in the
    /// game sheet — the site's own sign-up, with its username
    /// choice and profile creation, so the launcher never
    /// duplicates that logic. No downloaded copy is needed for
    /// this (it is just the website). No SSO: the user is creating
    /// the account there.
    func openCreateAccount() {
        guard isSignedIn == false else { return }
        gameTarget = GameTarget(url: Config.siteURL, ssoPayload: nil, title: "Create a Blox account")
    }

    /// The game sheet closed: the one-time SSO payload is gone
    /// (the game owns its session from here on, including signing
    /// out inside Blox — nothing resurrects it).
    func gameDismissed() {
        gameTarget = nil
    }

    /// Exchange the saved refresh token for a fresh ID token and
    /// build the Firebase localStorage user JSON for the next game
    /// view. Returns (outcome, payload). Mirrors main.js
    /// prepareGameSSO() outcomes exactly.
    private func prepareGameSSO() async -> (SSOOutcome, String?) {
        guard let record = KeychainService.loadRefreshToken() else {
            return (.noToken, nil)
        }
        do {
            let exchange = try await FirebaseAuthService.exchangeRefreshToken(record.refreshToken)
            // The exchange may ROTATE the refresh token — persist
            // the new one, or the next Play would use a dead token.
            var updated = record
            if exchange.refreshToken != record.refreshToken {
                updated.refreshToken = exchange.refreshToken
                updated.savedAt = Date().timeIntervalSince1970
                KeychainService.saveRefreshToken(updated)
            }
            let payload = try FirebaseAuthService.buildAuthUserJSON(
                record: updated, accessToken: exchange.idToken, expiresInSec: exchange.expiresIn)
            return (.signedIn, payload)
        } catch let error as AuthExchangeError {
            switch error {
            case .revoked:
                KeychainService.deleteRefreshToken()
                return (.revoked, nil)
            case .network:
                return (.exchangeFailed, nil)
            }
        } catch {
            return (.exchangeFailed, nil)
        }
    }

    private func ssoStatusMessage(_ outcome: SSOOutcome) -> String {
        switch outcome {
        case .signedIn:
            return "Signed in as \(session?.username ?? "your Blox account") — Blox opened as your launcher account."
        case .noToken:
            return "Blox opened signed out — this launcher sign-in has no saved sign-in to pass on. Sign out of the launcher and sign in again, then Play will sign Blox in automatically."
        case .revoked:
            return "Your saved sign-in was revoked — sign out of the launcher and sign in again to restore it. Blox opened signed out."
        case .exchangeFailed:
            return "Couldn't refresh your sign-in — Blox opened signed out. Sign in inside Blox to play as yourself."
        }
    }

    private func refreshInstalledState() async {
        let (state, live) = await BloxStore.checkForUpdates()
        installState = state
        if let live { liveVersion = live }
        switch state {
        case .upToDate:
            status = LauncherStatus(message: "You have the latest version.", kind: "done", percent: nil, received: nil)
        case .notInstalled(let size):
            let sizeTxt = size.flatMap(FirebaseAuthService.formatBytes).map { " — \($0)" } ?? ""
            status = LauncherStatus(message: "Blox isn't downloaded yet\(sizeTxt).", kind: "idle", percent: nil, received: nil)
        default:
            break
        }
    }
}
