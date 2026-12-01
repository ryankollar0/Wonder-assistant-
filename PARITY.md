# Wonder Assistant iOS 1.1 ↔ Android 2.13 parity

Android reference: `/workspace/phonepilot`, package `com.kollar.phonepilot`, versionCode 24, versionName 2.13.  
iOS: native WKWebView shell, bundle `com.kollar.wonderassistant`, version 1.1 (build 2).  
The iOS app now loads the **same WebView UI** (HTML, CSS, JS) as Android 2.13, plus an iOS `PilotNative` / `PPVault` bridge. Status key: **matched** (same behaviour), **substituted** (closest legal iOS alternative, explained in-app), **impossible** (Apple does not allow it; no fake button).

## Screens and look

| Item | Android 2.13 | iOS 1.1 |
|---|---|---|
| Tabs: Monitor, Controls, Voice, Assistant, Autopilot, Setup | Yes | **Matched** — same `index.html` / `style.css` |
| Welcome / first-run card (on-device, optional key, optional offline models) | `#aiIntro` | **Matched** |
| Talking face, mouth sync, face styles, backgrounds, accent, light/dark/auto, reduced motion, 40px targets, focus rings | Yes | **Matched** (same assets) |
| Wording, friendly cloud errors, memory empty state, a11y labels, TalkBack-hidden emoji | Yes | **Matched** (same assets) |
| Settings overlay over other apps, floating bubble, mini panel, headless overlay | Yes | **Substituted** — those controls live inside this app’s Setup / Voice tabs. iOS cannot draw over other apps. |
| Permissions activity, mail review activity, talk-face overlay activity | Separate activities | **Substituted** — same HTML loaded in this WebView where it applies |
| Home-screen label / icon | Wonder Assistant | **Matched** (display name + app icon) |

## Talk-back and conversation

| Item | Android | iOS |
|---|---|---|
| Talk back on/off, one setting everywhere | Yes | **Matched** — `AVSpeechSynthesizer` |
| Continuous conversation while the app is open | Yes | **Matched** — `SFSpeechRecognizer` |
| Word timings for the talking face | Yes | **Matched** |
| Always-on “Hey Wonder” / “Hey Pilot” wake word (background mic) | Yes (sherpa-onnx KWS) | **Impossible** as always-on. **Substituted:** Siri App Intent *“Hey Siri, ask Wonder …”* and tap-the-mic / keep a conversation going while the app is open |
| Background listening with the screen off, pocket pause, notification-listener fallback | Yes | **Impossible** / **Substituted** with the Siri intent and in-app listening |
| Custom voices from MP4 clips, singing, clip studio | Yes | **Substituted** — system voices (Samantha and other English voices). Clip-voice studio is not on iPhone |
| Vibration / haptics | Yes | **Matched** |

## Assistant / AI

| Item | Android | iOS |
|---|---|---|
| On-device rule brain (maths, units, lists, memory, translations, small talk) | Yes | **Matched** (same `brain.js` / `mind.js`) |
| Multi-turn context, conversation summaries | Yes | **Matched** |
| Memory facts, suggestions, recall by topic; encrypted store | Tink + Keystore | **Matched** — same UI, sealed with Keychain (`PPVault`) |
| Step-by-step reasoning (shown on request) | Cloud or Qwen3 thinking | **Matched** for cloud; on-device Qwen3 thinking needs llama.cpp (see models) |
| Answers with sources / web grounding | Yes | **Matched** (cloud + web lookup, CORS permitting) |
| Cloud presets: xAI Grok, OpenAI, Anthropic Claude, Gemini, OpenRouter, custom OpenAI-compatible; per-service keys; streaming; tools | Yes | **Matched** — keys only in the Keychain, never shipped |
| Friendly key/error messages | Yes | **Matched** (same UI) |
| Offline Qwen3 4B / 1.7B, Qwen2.5 1.5B / 0.5B, SmolVLM2 + mmproj; Wi-Fi download, resume, sha256 | Yes + llama.cpp generate | **Matched** for catalog, download, resume, sha256, delete. **Substituted** for *running* the model: inference is wired for a Mac-linked llama.cpp engine; until that engine is present the on-device rule brain and/or a cloud key answer instead, and the models card says so honestly |
| Camera “what am I looking at?” | Cloud vision or SmolVLM2 | **Matched** — camera / photo library + cloud vision (offline vision same caveat as models) |
| “Explain my screen” | Screenshot + vision | **Substituted** — iOS does not let an app capture other apps’ screens. Offers a photo of this screen or a photo you pick, and explains why |

## Device tools and commands

| Item | Android | iOS |
|---|---|---|
| Battery %, charging, thermal | Full (temp, voltage, current, health, ETA) | **Matched** for % / charging / low-power / thermal. **Substituted** for voltage, current, health, charge ETA (Apple does not expose them) — shown as “—” |
| Storage, RAM, CPU cores | Yes, per-core frequencies | **Matched** for storage, RAM, core count. **Substituted** for per-core MHz (not public on iOS) |
| Network type, Wi-Fi vs cellular | Yes, plus usage tallies | **Matched** for path type. **Substituted** for carrier RSSI / monthly tallies (not public) |
| Flashlight | Yes | **Matched** (`AVCaptureDevice` torch) |
| Volume | Set / adjust / mute streams | **Substituted** — can show a hint and open the volume affordance; iOS does not allow arbitrary stream levels |
| Brightness | System write-settings | **Substituted** — can dim *this* app’s screen (`UIScreen.brightness`) while Wonder is open; not a lasting system setting |
| Wi-Fi, Bluetooth, airplane, DND / Focus, rotation lock, ringer | System toggles | **Impossible** to flip from the app. **Substituted** — hand off a Siri Shortcut you already made (`shortcuts://run-shortcut?name=`) and a short explanation |
| Calls, SMS, email, maps, https URLs | Yes (direct SMS if permitted) | **Matched** as hand-off (`tel:`, `sms:`, `mailto:`, `maps:`, Safari). iOS cannot silently send an SMS |
| Contacts lookup | Yes | **Matched** (`CNContactStore`) |
| Calendar events | Via abilities | **Matched** (`EventKit`) |
| Timers, alarms, reminders | AlarmClock + notifications | **Matched** — local notifications + EventKit reminders |
| Clipboard get/set | Yes | **Matched** (`UIPasteboard`) |
| Battery / “how much are you using?” | Yes | **Matched** with the numbers iOS actually provides |
| Open another app, list launcher apps, usage stats | Yes | **Substituted** — can open public URL schemes / App Store pages; cannot list or force-open every app or read usage stats |
| Media play/pause/skip, now playing | Notification listener / media session | **Substituted** — limited Now Playing / media command where iOS allows; cannot hijack other apps |
| Notifications: read, reply, dismiss | Notification listener | **Impossible** — explained in-app |
| Accessibility service: tap other apps, global back/home, screen agent, “watch my screen” | Yes | **Impossible** — explained in-app |
| Autopilot that drives other apps | Yes | **Impossible** as phone control. In-app routines / reminders still work |
| Mail sort (IMAP, trash after confirm) | Yes | **Substituted** — can open Mail (`mailto:`); IMAP cleanup is not in 1.1 |
| Create / sign / install APKs (Creator, ApkForge) | Yes | **Impossible** — iPhone cannot install Android APKs |
| Self-update from GitHub Pages APK (sha + cert) | Yes | **Substituted** — checks the project’s release notes when you tap “Check for updates”, and tells you to install a new IPA with AltStore / Sideloadly (7-day refresh) |
| Overlay bubble, keep-alive foreground service | Yes | **Impossible** |

## Platform limits (always explained in-app, never as a dead button)

1. No control of other apps or system settings.  
2. No always-on wake word. Use *Hey Siri, ask Wonder …*, or talk while the app is open.  
3. Cannot read the notification shade or another app’s screen.  
4. Sideloaded with a free Apple ID: refresh signing every 7 days; no silent SMS; no APNs push (local notifications still work).

No API key is shipped in either build.

## Summary counts (1.1)

46 feature rows across the tables above:

- **Matched: 27** — same UI, conversation brain, talk-back, memory (Keychain), cloud providers including Claude, contacts, calendar, reminders, timers/alarms, flashlight, clipboard, camera/photo, URL hand-offs, sha-checked model catalog/downloads
- **Substituted: 13** — Siri “Hey Siri, ask Wonder …” instead of an always-on wake word; Shortcuts hand-off instead of flipping system settings; volume/brightness hints; system voices instead of clip-voice studio; sideload IPA updates; photo-of-this-screen instead of capturing other apps; llama.cpp *generate* pending a Mac-linked engine (downloads already work); IMAP mail sort not in 1.1
- **Impossible: 6** — reading the notification shade, accessibility control of other apps, Autopilot driving other apps, installing Android APKs, a draw-over-apps bubble / keep-alive foreground service, and always-on background microphone wake-word. Each is explained in the in-app “On this iPhone” card; there are no dead buttons
