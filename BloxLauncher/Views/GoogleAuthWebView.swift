// Blox Launcher for iOS — the Google sign-in sheet.
//
// The iOS version of the PC launcher's Google auth window
// (main.js openGoogleSignIn + auth-preload.js): it loads the live
// Blox site, so the site's own "Sign in with Google" runs on an
// authorized Firebase domain exactly as on the web. This sheet only
// WATCHES the site's Firebase session: the Firebase JS SDK
// persists the signed-in user in localStorage under
// firebase:authUser:<apiKey>:[DEFAULT]. The moment that key
// appears with a uid, the user has signed in on the site.
//
// Differences from the PC preload, forced by iOS:
//   * There is no preload script in WKWebView — the sheet polls
//     the key with evaluateJavaScript every 500 ms (same interval
//     as the PC preload's setInterval).
//   * The Firebase popup (the Google window) is a second WKWebView
//     created by WKUIDelegate and presented modally; when it
//     closes, it is dismissed. If the site falls back to
//     signInWithRedirect (popup-blocked), the main web view
//     navigates to Google and back — the poll keeps running and
//     catches the key when the page returns.
//   * The sheet never touches the page, never types anything,
//     never reads any password — it only reads that one
//     localStorage key, and it reports exactly once. Closing the
//     sheet without signing in is a no-op.
//
// Known risk (see README): Google sometimes refuses to sign in
// inside an embedded web view. If that happens, the login screen
// offers the browser sign-in fallback (GoogleSignInService).
import SwiftUI
import WebKit

/// A sheet that loads the live Blox site so the user can sign in
/// with Google there. Calls `onSignedIn` once, the moment the
/// site's Firebase session appears. Call `onCancel` from the
/// sheet's Cancel button.
struct GoogleAuthWebView: UIViewRepresentable {
    var onSignedIn: (ParsedAuthUser) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // The default data store: the session the site writes here
        // is the same store the game view reads, so a sign-in made
        // here is visible to the game too (SSO injection is still
        // the primary path — this is only the capture step).
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.uiDelegate = context.coordinator
        context.coordinator.webView = webView
        webView.load(URLRequest(url: Config.siteURL))
        context.coordinator.startPolling()
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // Nothing to update — the web view owns its own navigation.
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSignedIn: onSignedIn)
    }

    final class Coordinator: NSObject, WKUIDelegate {
        let onSignedIn: (ParsedAuthUser) -> Void
        weak var webView: WKWebView?
        private var popupWebView: WKWebView?
        private var popupController: UIViewController?
        private var timer: Timer?
        private var sent = false

        init(onSignedIn: @escaping (ParsedAuthUser) -> Void) {
            self.onSignedIn = onSignedIn
        }

        // MARK: - Polling the Firebase session (the PC preload's check())

        func startPolling() {
            stopPolling()
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                self?.check()
            }
            check()
        }

        func stopPolling() {
            timer?.invalidate()
            timer = nil
        }

        private func check() {
            guard !sent, let webView else { return }
            let js = "window.localStorage.getItem('\(Config.authUserKey)')"
            webView.evaluateJavaScript(js) { [weak self] result, _ in
                guard let self, !self.sent,
                      let raw = result as? String,
                      let parsed = FirebaseAuthService.parseStoredAuthUser(raw) else {
                    return // Not signed in yet, or a half-written value — keep polling.
                }
                self.sent = true
                self.stopPolling()
                self.onSignedIn(parsed)
            }
        }

        // MARK: - The Google popup (WKUIDelegate)

        /// The site's "Sign in with Google" opens a popup (the
        /// Firebase auth handler / Google). Present it as a second
        /// web view, modally. The popup is the Google/OAuth flow
        /// itself, not a new Blox window.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.uiDelegate = self
            popupWebView = popup
            let controller = UIViewController()
            controller.view = popup
            controller.modalPresentationStyle = .fullScreen
            popupController = controller
            // Present from the sheet's view controller (the web
            // view's window root). If there is no presenter, the
            // popup can't open — returning nil blocks it, and the
            // site falls back to signInWithRedirect.
            guard let presenter = webView.window?.rootViewController else { return nil }
            var top = presenter
            while let presented = top.presentedViewController { top = presented }
            top.present(controller, animated: true)
            popup.load(navigationAction.request)
            return popup
        }

        /// The popup closed itself (window.close() after Google
        /// finished) — dismiss it. The main page now has the
        /// session, and the poll picks it up.
        func webViewDidClose(_ webView: WKWebView) {
            if webView === popupWebView {
                popupController?.dismiss(animated: true)
                popupWebView = nil
                popupController = nil
            }
        }
    }
}
