// Blox Launcher for iOS — the game view.
//
// The iOS equivalent of the PC launcher's game window (main.js
// createGameWindow + game-preload.js): a WKWebView that loads the
// downloaded Blox page from the embedded local server, with the
// SSO payload injected before the page's scripts run.
//
// How it works, mirroring game-preload.js exactly:
//   * The view's WKUserScript runs at document start (before any
//     page script) and writes the Firebase localStorage user JSON
//     under firebase:authUser:<apiKey>:[DEFAULT] — so the page's
//     SDK init finds the user and restores the session.
//   * The write rule, so a live session is never clobbered:
//       - no stored session, or a DIFFERENT account stored →
//         write the launcher account in (the launcher account
//         wins; the status line says "Signed in as ...").
//       - the SAME account already stored → do NOT write: the SDK
//         may have refreshed its tokens since Play, and its copy
//         is fresher than the one-time payload.
//   * window.BLOX_IS_APP = true is set in the same script, so the
//     page hides things that only make sense on the website (e.g.
//     the "Download PC App" button) — same as the PC app's preload.
//   * When there is no payload (signed-out Play, no-token session,
//     a failed exchange), nothing is written and the page loads
//     exactly as it would signed out.
//   * The script runs once, at window creation: a sheet that is
//     already open keeps whatever sign-in it already has. Closing
//     the sheet destroys the web view; the next Play creates a
//     fresh one with a fresh SSO payload.
//
// window.open() links (the page's popups are OAuth handlers, not
// new Blox windows) load in the same web view.
import SwiftUI
import WebKit

struct GameView: View {
    @EnvironmentObject var model: LauncherModel
    var target: LauncherModel.GameTarget
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            GameWebView(url: target.url, ssoPayload: target.ssoPayload)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(target.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .onDisappear {
            // The one-time SSO payload is gone (the game owns its
            // session from here on, including signing out inside
            // Blox — nothing resurrects it).
            model.gameDismissed()
        }
    }
}

/// The WKWebView itself: configuration (with the document-start
/// SSO script) is fixed at creation, so a fresh Play always gets
/// a fresh script with a fresh payload.
struct GameWebView: UIViewRepresentable {
    var url: URL
    var ssoPayload: String?

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(
            source: Self.injectionScript(ssoPayload: ssoPayload),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        configuration.userContentController = controller
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // Nothing to update — the web view owns its navigation,
        // and the SSO script only applies at creation.
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// The document-start script. The SSO JSON is embedded as a
    /// JS string literal: JSON-encoding a Swift String gives a
    /// quoted, escaped literal, so no token value can break out
    /// of the string. When there is no payload, the script only
    /// sets BLOX_IS_APP.
    static func injectionScript(ssoPayload: String?) -> String {
        var script = "window.BLOX_IS_APP = true;\n"
        guard let ssoPayload,
              let encoded = String(data: (try? JSONEncoder().encode(ssoPayload)) ?? Data(), encoding: .utf8),
              !encoded.isEmpty else {
            return script
        }
        script += """
        try {
          var __bloxSSO = \(encoded);
          var __bloxKey = '\(Config.authUserKey)';
          var __bloxIncoming = JSON.parse(__bloxSSO);
          if (__bloxIncoming && typeof __bloxIncoming.uid === 'string' && __bloxIncoming.uid) {
            var __bloxExistingUid = null;
            try {
              var __bloxRaw = window.localStorage.getItem(__bloxKey);
              if (__bloxRaw) __bloxExistingUid = JSON.parse(__bloxRaw).uid || null;
            } catch (e) {}
            if (!__bloxExistingUid || __bloxExistingUid !== __bloxIncoming.uid) {
              window.localStorage.setItem(__bloxKey, __bloxSSO);
            }
          }
        } catch (e) {}
        """
        return script
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        /// Links that would open a new window (target=_blank, or
        /// window.open()): load them in the same web view instead.
        /// This is the one place that handles them — the policy
        /// check runs first and cancels the new-window navigation,
        /// so there is no second load.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
