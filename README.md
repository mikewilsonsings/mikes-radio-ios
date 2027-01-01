# Mike's Radio — Native iOS App (`v5.6.5`)

Full native Swift / SwiftUI + UIKit iOS port of `mikes-radio-android` (`com.mikesradio.club`), targeting **iOS 16.0+** (with interactive WidgetKit controls on iOS 17+).

## Features Included (Parity with Android v5.6.5)

- **Passkeys (WebAuthn / FIDO2) Support**:
  - Full passwordless Passkey sign-in and Passkey registration via `ASWebAuthenticationSession` (Face ID, Touch ID, iCloud Keychain, 1Password, and hardware keys — works on both signed builds and unsigned sideloaded IPAs) plus `webcredentials` Associated Domains entitlements and native JS alert/confirm/prompt dialogs for renaming and removing passkeys.

- **3D WebGL Club Shell & Bridge (`WKWebView`)**:
  - Injects a native `window.MikesRadioAndroid` proxy shim so 100% of `club.mikesradio.com/app/android-bridge.js`, live OTA sync (`/app/ota.json`), `radio-player.js`, `room3d-core.js`, and WebRTC Live Video Lounge camera/mic permissions work seamlessly out of the box.
  - Native Top Radio Bar, 4-Tab Unified Command Dock (`Club`, `Chat`, `Play`, `Menu`), 360° Neon Analog Virtual Joystick (WASD), Dynamic Interact FAB, Fullscreen Video Lounge 7-button Call Dock, Native Splash & Offline Recovery.
- **24/7 Native Background Radio Engine (`AVPlayer` + `AVAudioSession`)**:
  - Independent HLS (`live.m3u8`) and Direct MP3 (`radio.mp3`) playback with automatic failover, stall watchdog, `NWPathMonitor` Wi-Fi/5G reconnect, headphone-unplug pause, volume, mute, 25% ducking, 3-band EQ sync, Lock Screen / Control Center (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`), and AzuraCast metadata/artwork polling.
- **Live Club Chat, Isolated 1-on-1 DMs, Floating Chat Heads & Animated GIF Picker**:
  - Keyboard-safe top-docked Room Chat composer, OTA-synced Quick ModBot Command strip, Private DMs inbox, dedicated isolated 1-on-1 DM windows with other-sender alert banners, draggable edge-snapping in-app Floating DM Chat Heads with drag-to-trash dismiss, KLIPY / GIPHY / Curated animated GIF picker (`/gif-api/*`), and local notifications with inline Quick Reply.
- **4 Unified Hubs & Standalone Popups**:
  - **Music Hub**: Deck (playback, lyrics/direct/3D, Volume & 3-band EQ + presets, 3-wall visualizer, ambience/Winamp skins, Share / `.M3U` / `.PLS` export), Song Requests, On-Demand Jukebox, Queue & Lyrics, and Track Uploads & Community Vinyl Deck (B1 Secret Studio unlock, `.fileImporter` audio/cover multipart upload to `/api/upload-track`, My Tracks delete, Community Vinyl spin/stop).
  - **Club World Hub**: 19 rooms with floor filters, Disco / Crypt / 1926 Speakeasy Bars + Stage FX (Cryo, Confetti, Strobe), and B1 Library Books (Grimoire reader + Amazon).
  - **Play Hub**: Complete Native Chat Games Suite (Slots, Roulette, Plinko, Scratch-Off, Track Race, 3-Cup Shell, Prize Wheel, Duck Pond, SHIFT ZERO, Cyber-Arena 3D, Quest 3D, 16 Web Arcade games, Chess/Scrabble/Connect 4/Checkers/Tic-Tac-Toe, Wordle, Battleship, WordSphere, Music Bingo, Dice Duel, ModBot AI) with live ModBot video feed + dynamic in-app game launcher, 3,000+ Support Arcade browser, Events & Daily Check-In/Scavenger Hunts, and Club Shop (**Points Store via existing Stripe Checkout** in `SFSafariViewController`, 108 3D Cosmetics with Combos & Rarity filters, and ModBot Lounge Perks).
  - **Menu Hub & Popups**: 3D Controls & 3rd-Person Zoom slider, Account & VIP, App Alerts & OTA Sync, Login Sale Promo popup, 15-Dance Emote Picker, Live Trivia Night & Icebreaker auto-popups, NPC Dialogue, Alias Editor, Video Lounge Reactions & Controls, and Privacy/Terms viewer.
- **Home Screen Radio Widget (`MikesRadioWidget`)**:
  - Medium & Large WidgetKit widget displaying album art, live on-air status, track progress bar, neon equalizer bars, and interactive Play/Pause, Mute, and Refresh buttons (iOS 17+ `AppIntents`).

---

## How to Build the `.ipa`

### Option 1: GitHub Actions (No Mac Required — Recommended)

1. Push `/root/mikes-radio-ios` to a GitHub repository.
2. GitHub Actions automatically runs `.github/workflows/ios-build.yml` on `macos-15` (Xcode 16):
   - **Unsigned `.ipa` (default on every push)**: Download `MikesRadio-iOS-Unsigned-IPA` from the workflow run's **Artifacts** tab.
   - Install `MikesRadio-unsigned.ipa` on your iPhone/iPad using **Sideloadly**, **AltStore**, **SideStore**, or **TrollStore**.
3. **Optional Signed Ad-Hoc or TestFlight Build**:
   - Add these repository Secrets in GitHub (`Settings → Secrets and variables → Actions`):
     - `APPLE_TEAM_ID` — your 10-character Apple Developer Team ID
     - `APPLE_P12_BASE64` — base64-encoded Distribution `.p12` certificate
     - `APPLE_P12_PASSWORD` — password for the `.p12`
     - `APPLE_APP_PROFILE_BASE64` — base64-encoded `.mobileprovision` for `com.mikesradio.club`
     - `APPLE_WIDGET_PROFILE_BASE64` — base64-encoded `.mobileprovision` for `com.mikesradio.club.widget`
     - `APPLE_APP_PROFILE_NAME` — exact Name of the app provisioning profile
     - `APPLE_WIDGET_PROFILE_NAME` — exact Name of the widget provisioning profile
     - *(For TestFlight auto-upload)* `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_API_KEY_P8_BASE64`
   - Go to **Actions → Build iOS IPA → Run workflow** and select `signed_adhoc` or `testflight`.

### Option 2: Build Locally on a Mac

```bash
brew install xcodegen
./scripts/setup-xcode.sh
```

Select your Apple Team under **Signing & Capabilities** for both `MikesRadio` and `MikesRadioWidget`, choose your iPhone, and press **Run (⌘R)** or **Product → Archive**.
