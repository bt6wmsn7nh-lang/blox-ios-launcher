# Blox Launcher for iOS

The iOS equivalent of the Blox Launcher for Windows (PC launcher now v2.5.21; this iOS app mirrors the core v2.3 login/library/download/play flow — see gaps below): a native launcher app that downloads Blox, keeps it updated, and opens it already signed in.

**What it is:** a SwiftUI app (iOS 16.0+, iPhone and iPad) with a native login screen, a native library card, download progress, update checks, uninstall, and settings. Blox itself opens in a built-in web view, served from a small local HTTP server on the phone — never from a `file://` URL.

**What it is not:** a web wrapper. The launcher is a real app around the Blox page: it signs you in, downloads and updates the page, and works offline from the downloaded copy. See [Guideline 4.2](#app-store-guideline-42-the-real-risk) below — a bare wrapper would be rejected, and this is built not to be one.

**Price: free.** Free download, no in-app purchases, no paywall anywhere. (The App Store path still costs Apple's $99/yr Developer Program membership to *publish* — the free app price does not remove that fee. See [How Jeffery installs it](#how-jeffery-installs-it-the-primary-path--sideload-with-altstore).)

## How Jeffery installs it — the PRIMARY path: sideload with AltStore

This is the path Jeffery picked: **$0, his own iPhone, no $99.** It installs the app on his iPhone only — it is not the App Store, and it does not put Blox Launcher on the Store for anyone else. That is the trade, stated plainly:

| | Sideload (AltStore) | App Store |
|---|---|---|
| Cost | $0 | $99/yr Developer Program membership |
| Who can install it | Only Jeffery, on his own iPhone | Anyone, from the Store |
| How long it stays installed | 7 days per install (free Apple ID), then AltStore re-signs it automatically | Until he deletes it |
| Needs a Mac | No — AltServer runs on his Windows PC | No — the build runs on Codemagic |
| Needs an Apple Developer account | No — a free Apple ID | Yes, paid |

### Step 1 — Build the unsigned .ipa on Codemagic (free tier)

Codemagic is a cloud service that builds iOS apps on a Mac in the cloud. There is no Mac here, so this is how the app gets built at all. The free tier gives 500 macOS M2 minutes a month — this app builds in a few minutes.

1. Push this folder to a GitHub repo (for example `bt6wmsn7nh-lang/blox-ios-launcher`). It is just source — no secrets in it.
2. Go to [codemagic.io](https://codemagic.io) and sign up with GitHub (free).
3. Add the repo as an app. Codemagic reads `codemagic.yaml` from the repo.
4. Run the **`ios-sideload`** workflow. It builds the app and produces one artifact: **`BloxLauncher-unsigned.ipa`**.
5. Download the .ipa from the build page.

Why unsigned: AltStore signs the app on install with Jeffery's own free Apple ID. An unsigned .ipa is exactly what AltStore wants — a signed one from a paid account would not be installable this way, and building a signed one here would need a paid Apple Developer account anyway.

### Step 2 — Install AltServer on his Windows PC

AltStore has two parts: AltServer (runs on the PC) and AltStore (runs on the iPhone). AltServer is what installs apps onto the phone.

1. Go to [altstore.io](https://altstore.io) on the Windows PC and download **AltServer for Windows**.
2. Before installing AltServer, install **iTunes and iCloud from Apple's website** (apple.com) — **not** the Microsoft Store versions. AltServer needs the Apple versions to talk to the iPhone over USB. (The Microsoft Store versions do not work with AltServer.)
3. Install AltServer. It sits in the system tray (bottom-right, near the clock).
4. In AltServer, choose **Install AltStore** and pick his iPhone (connected by USB the first time).
5. AltServer asks for his Apple ID and password — this is his **free** Apple ID (the one his iPhone already uses). It is used only to sign the app for his own phone. It is never sent to Blox, to Codemagic, or to anyone else; AltStore's own sign-in is between him and Apple.

### Step 3 — Install Blox Launcher on his iPhone

1. On the iPhone, open **AltStore** (installed by step 2).
2. Go to **My Apps** and tap the **+** button.
3. Pick the `BloxLauncher-unsigned.ipa` file (get it onto the phone first — AirDrop does not exist on Windows, so use iCloud Drive, Google Drive, email it to himself, or copy it over USB).
4. AltStore signs it with his free Apple ID and installs it. The first time, iOS may ask to trust the developer certificate: **Settings → General → VPN & Device Management → tap his Apple ID → Trust**.
5. Open **Blox Launcher** and sign in with his Blox account (Google sign-in works — his account is Google-only).

### Keeping it installed — the 7-day certificates

A free Apple ID signs apps for **7 days**. After 7 days the app stops opening until it is re-signed. AltStore handles this automatically:

- Keep **AltServer running on the PC** and the iPhone on the **same Wi-Fi** as the PC.
- Turn on **background refresh** in AltStore (AltStore → Settings → Background Refresh). AltStore then re-signs the app in the background before the 7 days run out, so it just keeps working.
- If the app ever stops opening, open AltStore → My Apps → tap Blox Launcher → **Refresh**. (Or plug the phone into the PC and refresh over USB.)

Free Apple IDs are limited to **3 apps installed this way at a time**. Blox Launcher counts as one.

### If he ever gets a paid Apple Developer account

A paid account signs apps for **1 year** instead of 7 days, and AltStore refreshes those too. Nothing about the app changes — the same unsigned .ipa installs the same way.

## The App Store path — secondary / future (NOT what he's doing now)

Keep this for later, if he ever wants anyone else to install Blox Launcher from the Store. It is **not** the current plan, and none of it has been started.

**The honest $99:** making the app free to download does **not** remove Apple's $99/year Developer Program membership. That fee is Apple's charge for publishing on the App Store at all — there is no way to publish on the Store without it, free app or not. The $99 buys the *membership*; the app itself stays free, with no price and no in-app purchases.

Steps, when he wants it:

1. **Join the Apple Developer Program** — $99/year, at [developer.apple.com](https://developer.apple.com/programs/). Needs an Apple ID, and Apple asks for identity verification. (Jeffery is 15 and has no government ID — the account may need to be in a parent's name. That is a decision for him and his family, not something this project can do for him.)
2. **Create an App ID** for the bundle ID `com.blox.launcher` (or the bundle ID actually registered) in the Apple Developer portal, and note the Team ID.
3. **Set up code signing in Codemagic** (web UI): either the automatic iOS code signing with an App Store Connect API key, or a manually uploaded distribution certificate + provisioning profile.
4. Run the **`ios-appstore`** workflow in `codemagic.yaml`. It builds a signed archive, exports a signed .ipa, and uploads it to App Store Connect for **TestFlight**. The workflow fails fast with a clear message until steps 1–3 exist.
5. **TestFlight:** add testers (Jeffery, plus anyone he wants), install the TestFlight build on a real iPhone, and play Blox through it.
6. **Submit to the Store:** fill in the listing (see `docs/SUBMISSION-CHECKLIST.md`), attach the privacy policy URL, supply the demo account for reviewers, and submit. Only flip `submit_to_app_store` on in `codemagic.yaml` when the TestFlight build is tested and the listing is ready.

### Xcode Personal Team sideload — footnote only

Xcode's free "Personal Team" can also sideload an app with a free Apple ID (also 7-day certs), but it **needs a Mac with Xcode**. Jeffery has a Windows PC, so this path does not fit him. It is listed here only so nobody tries it and wonders why it does not work on Windows. AltStore is the path that fits.

## What the app does

Core PC-launcher flow, in iOS form:

| PC launcher | iOS launcher |
|---|---|
| Login gate (email/password, Google) | Native SwiftUI login screen. Email/password via Firebase Identity Toolkit REST. Google via a sheet that opens the live Blox site and signs in when the site's session appears (the PC launcher's auth-preload trick); fallback is ASWebAuthenticationSession + PKCE + `signInWithIdp` |
| Refresh token in `blox-token.json` (0600) | Refresh token in the iOS Keychain |
| SSO: exchange refresh token for a fresh ID token, inject the Firebase localStorage JSON before page scripts run | Same, via a WKUserScript at document start (see `Views/GameView.swift`) |
| Download / Play / Update / Uninstall, no bundled Blox seed | Same — the app ships with no Blox page; it downloads the Blox page from GitHub Pages (Vercel mirror fallback) on first use |
| Sign-out deletes the token | Same — sign-out deletes the Keychain token and the session |
| Password never stored, tokens never logged | Same |

### Why a local HTTP server, not a file:// URL

The downloaded page is served from a small HTTP server embedded in the app, on `http://127.0.0.1` (a loopback address, only reachable from the phone itself) at an ephemeral port. It is **not** loaded from a `file://` URL, because `localStorage` and Firebase Auth do not persist reliably on `file://` origins — the session would be lost every time the app closed, and the whole point of the launcher is staying signed in.

The server is hand-rolled on Apple's Network framework (`NWListener`, ~150 lines, `Services/LocalWebServer.swift`) with **zero third-party dependencies**. That was a deliberate choice: the obvious ready-made server, GCDWebServer, is **archived** (its maintainers stopped updating it), and the other common option, Swifter, has not been updated since March 2024. A hand-rolled server that only serves one file from memory, on loopback only, is less code to audit than a dependency that nobody maintains. (App Transport Security does not apply to loopback, so no ATS exception is needed.)

### Google sign-in, in detail

The owner's Blox account is Google-only — there is no Blox password for it — so Google sign-in is not a nice extra, it is the way he gets in.

1. **Primary — the live site, in a sheet.** The login screen's "Sign in with Google" opens the live Blox site in a `WKWebView` sheet. He taps the site's own "Sign in with Google" there, and the launcher signs in when the site's session appears in `localStorage` (key `firebase:authUser:<apiKey>:[DEFAULT]`, exactly like the PC launcher's `auth-preload.js`). Google's own popup is handled by a second `WKWebView` (`GoogleAuthWebView`). This path needs nothing extra — no client ID, no Firebase console change.
2. **Fallback — the browser sign-in.** "Having trouble signing in with Google?" runs `ASWebAuthenticationSession` with PKCE and exchanges the Google ID token with Firebase's `signInWithIdp` REST endpoint. This needs the Firebase project's **iOS OAuth client ID** (`Config.googleIOSOAuthClientID`) — which does not exist yet. Jeffery must register an iOS app in the Firebase console (free) and paste the client ID into `Config.swift`. Until then, the fallback button explains that honestly instead of failing silently.

## App Store Guideline 4.2 — the real risk

Apple's Guideline 4.2 ("Minimum Functionality") says an app must do more than repackage a website: **a bare WKWebView wrapper will be rejected.** This app is built not to be one:

- **Native SwiftUI login screen** — email/password fields, Google sign-in, error handling, all native. The web view never shows a login form.
- **Native library / download screen** — the compact Blox card, installed/latest versions, real sizes, download progress bar, update check, uninstall. All native SwiftUI.
- **Download, update, uninstall, settings** — native, with real progress and real state.
- **Offline from the downloaded page** — the app bundles the *downloaded* copy and plays from it without a connection (after the first download). A wrapper would just load a URL every time.
- **Single sign-on** — sign in once in the launcher, Blox opens already signed in. That is launcher functionality, not a web page.

Even so, 4.2 is a judgement call by a human reviewer, and the risk is real. The mitigations are the app's own features (above), plus the review-notes draft in `docs/SUBMISSION-CHECKLIST.md`, which explains what the app does that the website does not. The demo account is required: reviewers must be able to sign in — Jeffery supplies a test Blox account for review (never hard-code any account in the app).

## Project layout

```
BloxLauncher.xcodeproj/          Xcode project (generated by generate-pbxproj.py)
BloxLauncher.xcworkspace/        Workspace
BloxLauncher/
  BloxLauncherApp.swift          App entry (@main)
  BloxTheme.swift                Brand colours (Blox navy/blue, from the PC launcher)
  Config.swift                   Firebase config, URLs, bundle constants
  Models.swift                   Session, install state, download progress
  LauncherModel.swift            Central @MainActor view model (mirrors PC main.js)
  PrivacyPolicy.txt              Privacy policy text shown in-app (Settings)
  Info.plist                     App metadata, launch screen, orientations
  Assets.xcassets/               App icon (15 sizes) + launch logo + accent colour
  Services/
    FirebaseAuthService.swift    Firebase REST: sign-in, token exchange, SSO JSON
    KeychainService.swift        Refresh token in the iOS Keychain
    SessionStore.swift           Session file (username/email/uid, never the password)
    BloxStore.swift              Download / version check / uninstall
    LocalWebServer.swift         Hand-rolled loopback HTTP server (Network.framework)
    GoogleSignInService.swift    ASWebAuthenticationSession + PKCE fallback
  Views/
    ContentView.swift            Root: login screen or library
    LoginView.swift              Native login screen
    LibraryView.swift            The compact Blox card
    GameView.swift               WKWebView + SSO injection at document start
    GoogleAuthWebView.swift      Live-site Google sign-in sheet (+ popup web view)
    SettingsView.swift           Account, versions, privacy, sign out
codemagic.yaml                   Cloud build: ios-sideload (primary) + ios-appstore
docs/
  PRIVACY-POLICY.md              Privacy policy (also bundled in the app)
  SUBMISSION-CHECKLIST.md        App Store listing copy, screenshots, review notes
generate-pbxproj.py              Regenerates the .pbxproj (deterministic UUIDs)
README.md                        This file
```

The `.pbxproj` is generated by `generate-pbxproj.py` (deterministic UUIDs, so re-running it gives the same file). Edit the Swift files, then re-run the script only if files are added or removed.

## Configuration — what Jeffery (or a maintainer) must fill in

In `BloxLauncher/Config.swift`:

| Value | Status | What to do |
|---|---|---|
| `firebaseApiKey` | Filled in — `AIzaSyDW9ldFmSiKIUZBcLt_BX79cXw9KwrkpgM` | The public Firebase client key for `blox-b273c`, same as the Blox website. It is a client key, not a secret. |
| `googleIOSOAuthClientID` | **Empty — needs Jeffery** | Register an iOS app in the Firebase console (free, project `blox-b273c`), copy the iOS OAuth client ID, paste it here. Only needed for the Google *fallback* sign-in; the primary sheet path works without it. |
| `bundleID` | Placeholder — `com.blox.launcher` | If the App Store path is ever used, the bundle ID must match the App ID registered in the Apple Developer portal. |

No other configuration. No API keys, no secrets, no entitlements file (the app needs no special capabilities — the Keychain default access group needs none).

## What was verified, and what was NOT

**Verified on this machine (no Mac, no Xcode):**

- Swift syntax of every `.swift` file with the Swift 6.1.2 compiler (`swiftc -parse`) — see Verification below.
- `Info.plist` is valid XML and parses as a plist.
- `codemagic.yaml` is valid YAML with both workflows and the right keys.
- All 15 app-icon sizes are present at the exact pixel dimensions iOS requires (20/29/40/60/76/83.5 @1x–3x + 1024), plus the 512 launch logo.
- Project structure: every file referenced in the `.pbxproj` exists, every UUID in the scheme matches the target, braces balance.
- Line-by-line review of the auth / SSO / download logic against the PC launcher v2.3 (`auth.js`, `main.js`, `update.js`, `game-preload.js`, `auth-preload.js`): the REST endpoints, the localStorage key shape, the SSO write rule (do not clobber a live session for the same account), the version comparison, and the download flow all match.

**NOT verified — and not claimed:**

- The app has **never been compiled** into an .ipa here (no Xcode/macOS on this machine). The first real compile happens on Codemagic.
- It has **never run on a real iPhone**. The AltStore install, the sign-in, the SSO, the download, and the game have not been run end-to-end.
- It has **never been submitted to TestFlight or the App Store**, and App Store review has not looked at it. Guideline 4.2 is a judgement call — see above.
- The Google fallback sign-in cannot work until the iOS OAuth client ID is added (see Configuration).

## Version

- iOS app version: **1.0.0** (first iOS release). The Blox page version it downloads is tracked separately (page is at **V1.10** as of Dec 11, 2026; version naming changed from v2026-11-30.NN to V1.10 — parser/comparer handle both) — the launcher shows installed/latest page versions on the library card.
- PC launcher is at v2.5.21 (Dec 11, 2026). **Gaps vs PC, stated honestly:** no Store/Friends/News/Create tabs, no built-in games, no chat, no account-settings/recovery/2FA screens in the iOS app — login + library (download/play/update/uninstall) + settings only. Blox itself (all games, Shop, Studio) runs inside the downloaded page.
- AltStore route refreshed Dec 11, 2026: see **ALTSTORE-SETUP.md** (full step-by-step) and **altstore-source.json** (AltStore source template — per release, update version/date/downloadURL/size; size 0 is a placeholder until the first .ipa exists). Per Jeffery: **no iOS download popup/banner/homepage promotion** on the Blox site or PC launcher — this stays in the guide/files only.
