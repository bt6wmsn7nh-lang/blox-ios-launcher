# Blox Launcher on iPhone — free AltStore setup

Plain-language steps. Total cost: **$0**. You need: your Windows PC, your iPhone, a USB cable, and your free Apple ID (the one your iPhone already uses).

**Honest limits first (free Apple ID rules, not Blox rules):**
- The app is signed for **7 days** at a time. AltStore re-signs it automatically if your PC is on and on the same Wi-Fi — keep AltServer running.
- Max **3 sideloaded apps** at once (AltStore itself counts as one, Blox Launcher is the second).
- Refreshing needs your PC on the same Wi-Fi as your iPhone (or plug in USB).
- This installs Blox Launcher on **your iPhone only**. It is not the App Store.
- No popup or banner for this appears on the Blox website or PC launcher — this guide is the only place it lives.

---

## Part A — Get the project onto GitHub (so Codemagic can build it)

Codemagic builds iOS apps on a Mac in the cloud (free tier). It needs the project in a GitHub repo, with these at the **repo root**: `codemagic.yaml`, `BloxLauncher.xcodeproj/`, `BloxLauncher.xcworkspace/`, `BloxLauncher/`, `README.md`, `ALTSTORE-SETUP.md`, `altstore-source.json`, `docs/`, `generate-pbxproj.py`, `.gitignore`.

Two ways:
1. **Lucy does it in the browser** — creates repo `bt6wmsn7nh-lang/blox-ios-launcher` and uploads the files. Just say go. (No secrets in the project — the Firebase key in Config.swift is the public one from the website.)
2. **You do it** — github.com → New repository → name `blox-ios-launcher` → upload the *contents* of the `blox-ios-launcher` folder (not the folder itself) so `codemagic.yaml` sits at the top level.

## Part B — Build the .ipa on Codemagic (free)

1. Go to **codemagic.io** → **Sign up** → **Sign up with GitHub** (free plan). Approve access to your repos.
2. Click **Add application** → pick **blox-ios-launcher** → choose **codemagic.yaml** as the configuration (it auto-detects the file).
3. Click **Start new build** → workflow: **ios-sideload** ("Blox Launcher (Sideload — unsigned .ipa for AltStore)") → branch **main** → **Start build**.
4. Wait a few minutes. When it finishes green, open the build → **Artifacts** → download **BloxLauncher-unsigned.ipa** to your PC.
5. Get the .ipa onto your iPhone: iCloud Drive, Google Drive, or email it to yourself, then save it in the **Files** app. (Or skip this and use the AltStore source in Part E.)

If the build goes red, send Lucy the error text from the failed step — the app has never been compiled before, so a first-build fix is possible.

## Part C — AltServer on your Windows PC

1. Install **iTunes** and **iCloud** from **apple.com** (Apple's website). **NOT** the Microsoft Store versions — AltServer cannot use those. If you already have the Microsoft Store versions, uninstall them first, then install Apple's.
2. Go to **altstore.io** → download **AltServer for Windows** → install it.
3. Run AltServer. It lives in the system tray (bottom-right, near the clock — click the ^ arrow if you don't see it).
4. Plug your iPhone into the PC with USB. On the iPhone, tap **Trust** ("Trust This Computer?") and enter your passcode.
5. Click the AltServer tray icon → **Install AltStore** → pick your iPhone.
6. Enter your **Apple ID and password**. This is only used to sign apps for your own phone; it goes to Apple, not to Blox. If your Apple ID has two-factor authentication, AltStore may ask for an **app-specific password**: make one at appleid.apple.com → Sign-In and Security → App-Specific Passwords → generate one named "AltStore" and paste that instead of your real password.
7. Wait for "Installation Succeeded" on the PC.

## Part D — First open on iPhone

1. **Developer Mode** (iOS 16+): Settings → Privacy & Security → Developer Mode → turn ON → Restart → after restart, tap **Turn On** and enter passcode. (The option only appears after AltStore is installed.)
2. **Trust the app**: Settings → General → VPN & Device Management → tap your Apple ID → **Trust** → Trust again.
3. Open **AltStore** → Settings → sign in with the same Apple ID (app-specific password again if needed) → turn ON **Background Refresh** (this is what re-signs apps before the 7 days run out).
4. Keep AltServer running on the PC and both devices on the same Wi-Fi for automatic refresh.

## Part E — Install Blox Launcher

**Option 1 — from the .ipa file:** AltStore → **My Apps** → **+** (top-left) → pick `BloxLauncher-unsigned.ipa` from Files → wait for install → open **Blox Launcher** → sign in with your Blox account (Google sign-in works) → Download → Play.

**Option 2 — from the AltStore source (easier updates later):** once `altstore-source.json` is hosted in the repo and its downloadURL points at a real .ipa release, AltStore → **Browse** → **+** / Sources → Add Source → paste:
`https://raw.githubusercontent.com/bt6wmsn7nh-lang/blox-ios-launcher/main/altstore-source.json`
Then Blox Launcher appears in Browse with an Install/Update button. (Lucy updates the version + downloadURL in that file each release — see "Updating" below.)

## Keeping it working — the 7-day refresh

- Automatic: AltServer running on PC + same Wi-Fi + Background Refresh on = AltStore re-signs before expiry. You do nothing.
- Manual: AltStore → My Apps → Blox Launcher → **Refresh** (or the countdown badge). USB works too.
- If it expires anyway, the app just won't open — refresh in AltStore and it works again. Your Blox account/progress is online, nothing is lost.

## Updating Blox Launcher later

- Blox itself (the game page) updates inside the app like the PC launcher — no reinstall.
- A new launcher version = new .ipa from Codemagic (Part B) → install over the top via AltStore (Part E). With the source set up, it shows as an Update in AltStore Browse. Lucy bumps `version`, `date`, `downloadURL`, and `size` in `altstore-source.json` per release and uploads the .ipa as a GitHub Release asset.

## Troubleshooting

- **"Untrusted Developer"** when opening AltStore/Blox → Part D step 2 (Trust).
- **No Developer Mode option** → install AltStore first (Part C), then it appears; restart after turning it on.
- **"Maximum number of apps" / can't install** → free Apple ID = 3 sideloaded apps. Delete one in AltStore → My Apps (long-press) — remember AltStore itself counts.
- **App stopped opening after a week** → expired. AltStore → My Apps → Refresh with PC on same Wi-Fi or USB plugged in.
- **AltServer not found / refresh fails** → PC and iPhone on same Wi-Fi, AltServer running (tray icon), iTunes+iCloud are the apple.com versions, try USB. Windows Firewall: allow AltServer if prompted.
- **Apple ID password rejected** → use an app-specific password (Part C step 6).
- **Codemagic build red** → copy the failed step's error to Lucy. Common first-build issues are Xcode version pins (codemagic.yaml says how to bump) or a Swift compile error to fix in the project.
- **Google sign-in says browser not safe** → use email/password, or the fallback needs the iOS OAuth client ID added (README → Configuration; free Firebase console step).
