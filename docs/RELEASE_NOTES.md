# Wonder Assistant for iPhone 1.0

Native iPhone app (WKWebView shell around the 1.1 web app). This IPA is **unsigned**. Install it with a **free Apple ID** using [AltStore](https://altstore.io/) or [Sideloadly](https://sideloadly.io/). Those tools sign it on your computer.

See `docs/SIDELOAD.md` for step-by-step install and the 7-day refresh.

## What’s in this build

- Offline copy of the Wonder Assistant iPhone UI (web layer 1.1)
- Native speech recognition (`SFSpeechRecognizer`) and talk-back (`AVSpeechSynthesizer`)
- Haptics on the mic and when a timer or reminder fires
- Local notifications for timers and reminders, which can still fire after you leave the app
- Hand-off of `tel:`, `sms:`, `mailto:`, `maps:`, and `shortcuts://` URLs to the matching system app
- Bundle id `com.kollar.wonderassistant`, minimum iOS 16

No API keys are included. Cloud AI still uses a key you paste in yourself, stored encrypted on the device.
