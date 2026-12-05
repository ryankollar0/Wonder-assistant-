# Wonder Assistant for iPhone 1.2

Native iPhone app for **iOS 15.0 and later**: iPhone 6s, 6s Plus, SE (1st generation), 7, 7 Plus, and every newer iPhone. This IPA is **unsigned**. Install it with a **free Apple ID** using AltStore or Sideloadly.

## What’s in this build

- Same Android 2.13 UI as 1.1, with safe areas for the notch and Dynamic Island and a layout that fits a 4-inch SE through Pro Max
- Cloud answers stream token by token instead of waiting for the full reply
- On-device Qwen chat (llama.cpp) runs on iOS 16.4 or later. iOS 15 phones keep the built-in brain and an optional cloud key
- Siri “Ask Wonder Assistant” needs iOS 16. On iOS 15, use the mic
- Bundle id `com.kollar.wonderassistant`, version **1.2**, build **3**, minimum iOS **15.0**
- GitHub Actions produces `WonderAssistant-1.2-unsigned.ipa` and the `ios-v1.2` release. The `ios-v1.1` release is unchanged

# Wonder Assistant for iPhone 1.1

Native iPhone app (WKWebView shell around the **Android 2.13** web UI). This IPA is **unsigned**. Install it with a **free Apple ID** using [AltStore](https://altstore.io/) or [Sideloadly](https://sideloadly.io/). Those tools sign it on your computer.

See `docs/SIDELOAD.md` for step-by-step install and the 7-day refresh. See `PARITY.md` for the feature-by-feature matrix.

## What’s in this build

- Same screens, colors, face, wording, and tabs as Android Wonder Assistant 2.13 (`monitor`, `controls`, `voice`, `assistant`, `autopilot`, `setup`)
- Native `PilotNative` prompt-bridge: calls, SMS, email, maps, URLs, contacts (`CNContactStore`), calendar and reminders (`EventKit`), alarms and timers (local notifications), camera/photo for vision, flashlight (`AVCaptureDevice` torch), battery and device info, clipboard, volume hint
- Shortcuts hand-off (`shortcuts://run-shortcut?name=`) as the closest stand-in for settings toggles
- Siri App Intent: **Hey Siri, ask Wonder …** as the wake-word substitute
- Cloud providers including xAI Grok, OpenAI, Anthropic Claude, Gemini, OpenRouter, and a custom OpenAI-compatible endpoint. Keys live in the Keychain only. No API key is shipped
- Offline model catalog matches Android (Qwen3 1.7B / 4B, Qwen2.5 1.5B / 0.5B, SmolVLM2 256M) with resume and sha256-checked downloads. Downloaded Qwen chat models generate on the device with llama.cpp and stream tokens as they are produced. Cloud answers also stream token by token. Offline vision still uses a cloud key when you add one
- Honest in-app “On this iPhone” card for things Apple forbids (other apps, system settings, notification shade, always-on wake word). No broken buttons
- Bundle id `com.kollar.wonderassistant`, version **1.1**, build **2**, minimum iOS 16
- GitHub Actions produces `WonderAssistant-1.1-unsigned.ipa` and tags `ios-v1.1`, with packaging checks (bundle id, `WebApp/index.html`, `Assets.car`) and tag recreate

# Wonder Assistant for iPhone 1.0 (previous)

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
