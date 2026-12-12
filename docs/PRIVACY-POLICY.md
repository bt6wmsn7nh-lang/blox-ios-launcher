# Blox Launcher — Privacy Policy

**Last updated: December 5, 2026**

Blox Launcher is a launcher app for Blox, a free user-created games platform. This policy explains what the app collects, what it stores on your device, and what it does not do.

> This is the same text bundled in the app at `BloxLauncher/PrivacyPolicy.txt` and shown in Settings → Privacy Policy. If the two ever disagree, this file is the one to fix first, then copy it into the app bundle.

## 1. What Blox Launcher does

Blox Launcher downloads the Blox web app (blox.html) from the Blox GitHub Pages site, stores that downloaded copy on your iPhone, and opens it in a built-in browser view so you can play Blox. It checks the Blox version online so it can offer updates.

## 2. Your Blox account

To play Blox you sign in with your Blox account (email and password, or Google). Signing in is handled by Firebase Authentication (Google LLC) on the blox-b273c project, the same service the Blox website uses.

- Your Blox password is sent once to Firebase to sign in. It is never stored on your iPhone, and it is never logged.
- After you sign in, the app stores a Firebase refresh token in the iPhone Keychain (the secure storage built into iOS). The token is used only to keep you signed in between sessions and to exchange it for a fresh sign-in token when you press Play, so Blox opens already signed in.
- Signing out deletes the stored token from the Keychain.
- Your Blox username, email address and account ID are stored in the app's local session file so the launcher can show who is signed in.

## 3. What the app stores on your device

- The downloaded Blox page (blox.html) and its version number.
- Your Blox session (username, email, account ID) and the Firebase refresh token in the Keychain.
- Nothing else. The app does not keep a copy of your Blox progress, inventory, friends, chats or purchases — those live on the Blox servers and in Firebase, under the Blox website's own data handling.

## 4. What the app does not collect

- The app has no analytics, no advertising, no tracking SDKs, and no crash reporting.
- The app does not collect your location, contacts, photos, or device identifiers.
- The app does not sell, share, or send your data to anyone other than the services needed to sign you in and play Blox (Firebase Authentication, Firestore, and the Blox GitHub Pages host).

## 5. Network requests the app makes

- Firebase Identity Toolkit (identitytoolkit.googleapis.com) — sign in, token exchange, and Google sign-in.
- Firebase Secure Token (securetoken.googleapis.com) — exchanging the stored refresh token for a fresh sign-in token at Play.
- Firestore (firestore.googleapis.com) — reading your Blox profile (username) after sign-in.
- GitHub Pages (bt6wmsn7nh-lang.github.io) — downloading the Blox page and checking its version.
- accounts.google.com — only while you sign in with Google, in the sign-in sheet.

## 6. Children

Blox is used by players under 18. Blox Launcher does not knowingly collect any personal information from children beyond what is needed to sign them into their own Blox account, as described above. A parent or guardian can delete all of the app's stored data by signing out and uninstalling the app.

## 7. Deleting your data

- Sign out in Settings to delete the stored sign-in token and session from this iPhone.
- Uninstall Blox in the library to delete the downloaded Blox page.
- Uninstall the app to remove everything the app stored on the device.
- Your Blox account itself is stored online by the Blox service; deleting the app does not delete your Blox account. To delete your Blox account, use the account controls on the Blox website.

## 8. Changes to this policy

If this policy changes, the new version will be included in the next update of the app.

## 9. Contact

Questions about this policy or about Blox can be raised through the Blox website or the Blox Discord server linked from it.

---

**Hosting note (for the App Store listing):** App Store Connect asks for a privacy-policy URL. Host this file somewhere public before submitting — the Blox GitHub repo is the natural place (for example, a `privacy-policy.md` in the `blox-ios-launcher` repo, rendered by GitHub, or a page on the Blox site). Do not submit with a placeholder URL.
