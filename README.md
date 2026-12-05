# Wonder Assistant for iPhone (native app)

A real iPhone app you install with a **free Apple ID** using AltStore or Sideloadly. Version **1.1** is a WKWebView shell around the **Android 2.13** Wonder Assistant UI, plus a native `PilotNative` bridge (speech, talk-back, contacts, calendar, flashlight, clipboard, camera, cloud keys in the Keychain, sha-checked offline model downloads, Siri “ask Wonder”, local notifications, and URL / Shortcuts hand-offs).

- **Bundle id:** `com.kollar.wonderassistant`
- **Display name:** Wonder Assistant
- **Version:** 1.2 (build 3). Android parity: 2.13 (versionCode 24)
- **Minimum iOS:** 15.0 (iPhone 6s, 6s Plus, SE 1st gen, 7, 7 Plus, and newer)
- **Suggested GitHub repo for the Mac cloud build:** `ryankollar0/wonder-assistant-ios`

The feature-by-feature matrix versus Android 2.13 is in **[PARITY.md](PARITY.md)**. This tree is self-contained. It does **not** change the Android app, the Safari Home Screen web app source in `/workspace/wonder-ios`, or the Fourfold Fury repo.

## What is native vs web

The UI, conversation brain, encrypted memory, and optional cloud AI (your own key) are the existing web app, bundled offline under `WonderAssistant/WebApp/`.

When the page runs inside this app, `ios-bridge.js` talks to Swift through a synchronous `prompt(..., 'wonder-native')` bridge (the same `PilotNative` API the Android WebView uses). A short “On this iPhone” card in Setup explains Apple limits honestly.

| Feature | Native API | Why |
|---|---|---|
| Speech in | `SFSpeechRecognizer` + microphone | More reliable than `webkitSpeechRecognition` in a WKWebView |
| Talk back | `AVSpeechSynthesizer` | More reliable than `speechSynthesis`, with word timings for the talking face |
| Haptics | `UIImpactFeedbackGenerator` / `UINotificationFeedbackGenerator` | Mic tap and timer/reminder fire |
| Reminders & timers | `UNUserNotificationCenter` local notifications | Can still fire after you leave the app (no APNs, so a free Apple ID is enough) |
| `tel:`, `sms:`, `mailto:`, `maps:`, `shortcuts://`, http(s) | `UIApplication.open` | WKWebView cannot reliably open those schemes itself |

Still not possible (Apple does not allow this for a sideloaded app either): controlling other apps or system settings, an always-on “Hey Wonder” wake word, or reading the notification shade / another app’s screen.

No API key is shipped. If you add a cloud key, it stays encrypted on the device the same way as in the web app.

## Install on an iPhone

1. Have GitHub Actions (`.github/workflows/build-ipa.yml`) build `WonderAssistant-1.2-unsigned.ipa` on `macos-latest`, or build it yourself on a Mac (below).
2. Sideload that IPA with a free Apple ID. Step-by-step: **[docs/SIDELOAD.md](docs/SIDELOAD.md)**.
3. Refresh the signing at least every **7 days**.

## Build the Xcode project (no Xcode project file is committed)

[XcodeGen](https://github.com/yonaskolb/XcodeGen) generates `WonderAssistant.xcodeproj` from `project.yml`. You do not need a Mac to *author* the project; you do need a Mac (or this repo’s GitHub Actions runner) to compile it.

```bash
brew install xcodegen   # on a Mac
xcodegen generate
xcodebuild -project WonderAssistant.xcodeproj -scheme WonderAssistant \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= build
# then zip Payload/Wonder Assistant.app as WonderAssistant-1.2-unsigned.ipa
```

Do not add a signing certificate or provisioning profile to this repo.

## Refresh the bundled web app

```bash
scripts/sync-webapp.sh /path/to/wonder-ios/phonepilot/ios
```

That copy is then patched to load `js/native-bridge.js`. The script never writes a keystore or an API key.

## Tests and lint (Linux is enough)

```bash
scripts/lint.sh          # plists, YAML, JSON, Swift braces, no secrets
npm install              # Playwright
npx playwright install webkit
npm test                 # existing iPhone WebKit tests against the bundled WebApp, plus native-bridge checks
```

The unsigned IPA itself cannot be produced or installed on Linux.

## Layout

```
project.yml                          # XcodeGen spec
WonderAssistant/                     # Swift app + Info.plist + assets + WebApp/
.github/workflows/build-ipa.yml      # unsigned IPA + GitHub release ios-v1.0
scripts/                             # sync, icons, lint, package
docs/SIDELOAD.md
```
