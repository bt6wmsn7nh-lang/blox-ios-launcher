// Blox Launcher for iOS — configuration.
//
// Same public Firebase project as the Blox page and the PC launcher
// (blox-b273c). The API key is public by design: it identifies the
// project, it is not a secret, and it cannot sign anyone in alone.
// (Same note as the PC launcher's auth.js and the public Blox page.)
import Foundation

enum Config {
    /// Firebase project that Blox lives in.
    static let firebaseProjectID = "blox-b273c"
    /// Public Firebase web API key (identifies the project only).
    static let firebaseAPIKey = "AIzaSyDW9ldFmSiKIUZBcLt_BX79cXw9KwrkpgM"

    /// The live Blox site. Used for the version check, the Google
    /// sign-in sheet (the site's own sign-in runs there), and the
    /// "Create a Blox account" flow. The GAME itself never loads
    /// from here — it always loads from the downloaded copy served
    /// by the local server (Guideline 4.2: the app is a launcher
    /// with a bundled/offline copy, not a frame around the live site).
    static let siteURL = URL(string: "https://bt6wmsn7nh-lang.github.io/blox/")!

    /// Site mirrors in order: GitHub Pages primary, Vercel
    /// fallback (same order as the PC launcher's mirror fallback).
    /// If Pages is busy/down, the version check and the Google
    /// sign-in sheet can use Vercel — same Blox page either way.
    static let siteURLs: [URL] = [
        URL(string: "https://bt6wmsn7nh-lang.github.io/blox/")!,
        URL(string: "https://blox-topaz.vercel.app/")!,
    ]

    /// The raw page file. Download fetches this and verifies the
    /// version string before accepting it (same as the PC launcher).
    static let rawPageURL = URL(string: "https://raw.githubusercontent.com/bt6wmsn7nh-lang/blox/main/index.html")!

    /// Download sources in order: raw GitHub file primary, Vercel
    /// mirror fallback (serves the identical index.html).
    static let rawPageURLs: [URL] = [
        URL(string: "https://raw.githubusercontent.com/bt6wmsn7nh-lang/blox/main/index.html")!,
        URL(string: "https://blox-topaz.vercel.app/")!,
    ]

    /// The localStorage key the Firebase JS SDK (v10.12.2 compat)
    /// persists the signed-in user under. The SSO injection writes
    /// this key before the page's scripts run; the Google sign-in
    /// sheet polls for it, exactly like the PC launcher's
    /// auth-preload.js.
    static var authUserKey: String {
        "firebase:authUser:\(firebaseAPIKey):[DEFAULT]"
    }

    /// Bundle identifier. MUST match the App ID Jeffery creates in
    /// the Apple Developer portal (App Store path) — or the bundle
    /// ID AltStore signs with (sideload path). Change this in the
    /// project settings, not here: the value lives in Info.plist /
    /// the build settings, this constant is only for the OAuth
    /// redirect scheme.
    static let bundleID = "com.blox.launcher"

    // MARK: - Google sign-in fallback (ASWebAuthenticationSession)
    //
    // The PRIMARY Google path is the WKWebView sheet (see
    // GoogleSignInService): the live Blox site runs its own
    // "Sign in with Google" there, and the app reads the site's
    // stored Firebase session — the exact PC launcher trick.
    //
    // Google sometimes refuses to sign in inside an embedded web
    // view ("This browser or app may not be safe"). If that happens,
    // the FALLBACK is a real browser sign-in:
    // ASWebAuthenticationSession + Google OAuth (PKCE) + the
    // Identity Toolkit signInWithIdp REST endpoint. That flow needs
    // the Firebase project's *iOS* OAuth client ID, which does not
    // exist yet: Jeffery must register an iOS app in the Firebase
    // console (free — console only, no $99) and paste the client ID
    // here. Until then the fallback button explains that honestly
    // instead of failing silently.
    //
    // Where to find it: Firebase console → blox-b273c → Project
    // settings → Your apps → Add app → iOS → bundle ID
    // com.blox.launcher → the GoogleService-Info.plist it offers
    // contains CLIENT_ID (looks like
    // 123456789012-abcdefghijklmnopqrstuvwxyz.apps.googleusercontent.com).
    // Paste the whole client ID string below. The redirect scheme
    // (reversed client ID) is registered in Info.plist as
    // CFBundleURLSchemes — update that entry to match.
    static let googleIOSOAuthClientID = ""

    /// The reversed client ID, used as the OAuth redirect scheme
    /// (com.googleusercontent.apps.<numbers>-<letters>). Empty until
    /// `googleIOSOAuthClientID` is filled in.
    static var googleRedirectScheme: String? {
        guard !googleIOSOAuthClientID.isEmpty else { return nil }
        let id = googleIOSOAuthClientID
            .replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(id)"
    }
}
