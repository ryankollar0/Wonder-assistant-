# Sideload Wonder Assistant with a free Apple ID

Apple will not let a website install a real iPhone app the way Android installs an APK. With a **free Apple ID** you sign the unsigned IPA on a computer and put it on your iPhone. The signature lasts **7 days**. After that the app icon still shows, but opening it fails until you refresh the signature.

You need a computer (Mac, Windows, or Linux for AltStore) and the iPhone on the same Wi-Fi, or a USB cable.

The IPA from GitHub Actions is `WonderAssistant-1.2-unsigned.ipa`. Download it from the Actions artifact or from the `ios-v1.2` release. It installs on iOS 15.0 and later (iPhone 6s and newer).

## Before you start

1. On iOS 16 or later: **Settings → Privacy & Security → Developer Mode**. Turn it on and restart if iPhone asks. iOS 15 does not have Developer Mode.
2. Use the same Apple ID you will type into AltStore or Sideloadly. A free iCloud Apple ID is enough. You do not need a paid Apple Developer account.

## Option A — AltStore (refresh is easier later)

1. On a computer, install [AltServer](https://altstore.io/) and follow its setup (Mail plugin on a Mac, or the AltServer app on Windows).
2. Connect the iPhone, or join the same Wi-Fi and leave AltServer running.
3. Install **AltStore** onto the iPhone from AltServer (the menu on the computer: Install AltStore).
4. On the iPhone, open AltStore, sign in with your free Apple ID, then use **My Apps → +** (or open the IPA with AltStore / Share it in) and pick `WonderAssistant-1.2-unsigned.ipa`.
5. If iPhone says the developer is untrusted: **Settings → General → VPN & Device Management** (or Device Management) → your Apple ID → **Trust**.
6. Open **Wonder Assistant**.

Keep AltServer running on a computer you use often. AltStore can refresh the app over the network before the 7 days run out. You can also tap **Refresh** in AltStore.

## Option B — Sideloadly (one-shot install from a computer)

1. Install [Sideloadly](https://sideloadly.io/) on a Mac or Windows PC.
2. Connect the iPhone with a cable and trust the computer if asked.
3. Drag `WonderAssistant-1.2-unsigned.ipa` into Sideloadly.
4. Enter your free Apple ID and start the sideload. Sideloadly signs the app and installs it.
5. Trust the developer as in step 5 above if iPhone asks.
6. Open **Wonder Assistant**.

To refresh before day 7, plug the phone in again and sideload the same IPA (or use Sideloadly’s refresh). Installing again keeps your on-device data (memory, notes, encrypted keys) because the bundle id stays `com.kollar.wonderassistant`.

## Limits of a free Apple ID

- At most **3 apps** sideloaded at once (Apple’s free-account cap).
- Signing expires after **7 days**. Refresh before then.
- **Local notifications** (timers and reminders) work. Remote push from a server does not, and this app does not use it.
- No App Store listing, TestFlight, or paid-account capabilities (associated domains, and so on). This app does not need those.

## If it will not open

- “Untrusted developer”: trust the Apple ID under Settings → General → VPN & Device Management.
- “Developer Mode required”: turn on Developer Mode and restart.
- “Integrity could not be verified” after a week: refresh the signing with AltStore or Sideloadly.
- Microphone or speech denied: Settings → Wonder Assistant → allow Microphone and Speech Recognition.

## The Safari Home Screen app is still there

The web app at https://ryankollar0.github.io/-Fourfold-fury/phonepilot/ios/ still works if you add it from Safari. It does not need a 7-day refresh. The native app is the installable one with more reliable voice, talk-back, and notifications.
