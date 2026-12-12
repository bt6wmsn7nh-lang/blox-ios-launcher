# Blox Launcher — App Store Submission Checklist

For the **future** App Store path only. Jeffery is installing via AltStore sideload right now (see README.md) — none of this has been started, and none of it should be started until he says so. This checklist exists so the path is ready when he wants it.

## Pricing

- **Price tier: Free.** Free download, no price, no in-app purchases, no paywall anywhere.
- The $99/yr Apple Developer Program membership is still required to publish — the free price does not remove it. See README.md for the honest explanation.

## Listing copy (draft)

**App name:** Blox Launcher

**Subtitle (30 characters max):** Play Blox, signed in, offline

**Description (draft):**

> Blox Launcher is the way to play Blox on iPhone.
>
> Sign in once with your Blox account — email and password, or Google — and Blox opens already signed in, every time. The launcher downloads Blox to your iPhone, keeps it updated, and lets you play from the downloaded copy even without a connection.
>
> - One-tap Play: Blox opens already signed in — no logging in every time.
> - Always up to date: the launcher checks for new Blox versions and updates with a progress bar.
> - Works offline: play from the downloaded copy when you have no connection.
> - Your account, your progress: your Blox account, inventory, friends and games are all saved online, exactly as on the Blox website.
>
> Blox is a free platform for playing and creating games. You need a free Blox account to play.

**Keywords (100 characters max, comma-separated):** blox, games, launcher, play, create, avatar, friends, obby, tycoon

**Support URL:** the repo (https://github.com/bt6wmsn7nh-lang/blox-ios-launcher) until a support page exists.

**Privacy policy URL:** host `docs/PRIVACY-POLICY.md` publicly first (see the hosting note at the bottom of that file). Do not submit with a placeholder URL.

**Category:** Games (primary). Entertainment as a secondary consideration — Games is the honest one: the app exists to play Blox games.

## Screenshots — plan (do NOT fake these)

Screenshots must be real screenshots of the app running on a real iPhone (or the iOS Simulator from a Codemagic/local build). **Do not generate, mock up, or fake screenshots.** Take them after the first TestFlight build works:

1. **Login screen** — native SwiftUI login with the Blox logo, email/password, "Sign in with Google".
2. **Library** — the compact Blox card, INSTALLED pill, versions, PLAY button.
3. **Downloading** — the card mid-download with the progress bar and real size.
4. **Playing Blox** — the game open in the app (a built-in Blox game, e.g. the home screen or Coin Rush), showing it is the real Blox page inside the launcher.
5. **Settings** — account, versions, privacy, sign out (shows the app is a real launcher, not a web view).

Sizes needed (App Store Connect): 6.7" (1290×2796), 6.5" (1284×2778), 5.5" (1242×2208). Take them on the largest device available and let Connect scale down, or take each size.

**App preview video (optional):** a short screen recording of sign-in → download → Play. Only if a real recording exists — do not animate a mock-up.

## Age rating

Fill in the App Store Connect age-rating questionnaire honestly. The honest answers, based on what Blox is:

- Blox is a user-created games platform: it has user-generated content, in-game chat, and user profiles.
- Expect the rating to land at **12+** (user-generated content, chat, mild cartoon violence in some built-in games) — do not guess a lower rating to get through review; the questionnaire decides, and a wrong rating is a rejection reason.
- Note in review notes that Blox has its own moderation (Admin panel, reporting) — see below.

## Review notes (draft — paste into App Store Connect)

> Blox Launcher is a launcher for Blox, a free user-created games platform (like Roblox). It is not a repackaged website:
>
> - The login screen, library, download progress, update check, uninstall and settings are all native SwiftUI — the web view never shows a login form.
> - The app downloads the Blox page to the device and plays from that downloaded copy, including offline. A wrapper would load a URL every time.
> - Sign in once in the launcher and Blox opens already signed in (single sign-on), which is launcher functionality, not a web page.
>
> Demo account for review:
> - Email: [Jeffery supplies a test Blox account — never hard-code any account in the app]
> - Password: [supplied separately to the reviewer]
> - The test account has coins and a few games so the reviewer can play, not just look at the home screen.
>
> To review: sign in (or use the demo account), tap DOWNLOAD BLOX, wait for the download, tap PLAY. Blox opens signed in. Settings → Sign out removes the stored sign-in.
>
> Blox has user-generated content and in-game chat. Moderation is built into Blox (Admin panel, reporting, and a 1-hour timed ban for removed content). If the reviewer finds any content that concerns them, they can report it in-app.

## Demo account — required

**Reviewers must be able to sign in.** A test Blox account with some coins and games must exist before submission, and its credentials go in the review notes (App Store Connect has a field for this — do not put credentials in the app, in the repo, or in any screenshot).

- Jeffery supplies the test account. It must be a throwaway account, not his own (reviewers will play with it).
- Never hard-code any account in the app.

## Before submitting

- [ ] Apple Developer Program membership active ($99/yr).
- [ ] App ID created for `com.blox.launcher` (or the registered bundle ID).
- [ ] Code signing set up in Codemagic (App Store Connect API key or certificate + profile).
- [ ] `ios-appstore` workflow run on Codemagic; signed .ipa uploaded to App Store Connect.
- [ ] TestFlight build installed on a real iPhone and played through: sign-in (email + Google), download, Play, update check, uninstall, sign out.
- [ ] Privacy policy hosted at a public URL; URL entered in App Store Connect.
- [ ] Listing copy, keywords, category, screenshots (real), age rating questionnaire filled in honestly.
- [ ] Review notes + demo account entered in App Store Connect.
- [ ] App Store Connect privacy "nutrition labels" filled in: the app collects no data itself beyond the Blox sign-in (see PRIVACY-POLICY.md §5 for the network requests). The Firebase sign-in is account data the user provides to play.
- [ ] `submit_to_app_store` flipped on in `codemagic.yaml` only after all of the above.
