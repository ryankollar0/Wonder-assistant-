# Wonder Assistant iOS native — progress

Started: 2026-12-01 06:15 America/New_York
Finished: 2026-12-01 06:24 America/New_York

## Goal
Native iOS app (WKWebView shell) of Wonder Assistant for sideloading with a free Apple ID (AltStore / Sideloadly). Bundle id `com.kollar.wonderassistant`, display name Wonder Assistant, minimum iOS 16. Do not push, and do not touch `-Fourfold-fury`.

## Status
- [x] Inspected `/workspace/wonder-ios` (web app 1.1)
- [x] Scaffold `/workspace/wonder-ios-native` (XcodeGen `project.yml`, Swift sources, Info.plist)
- [x] Copy web app into `WonderAssistant/WebApp` + `js/native-bridge.js`
- [x] App icons from existing 512px icon (full-bleed RGB, all required sizes including 1024)
- [x] Native bridges: speech in (SFSpeechRecognizer), TTS (AVSpeechSynthesizer), haptics, local notifications, tel/sms/maps/mailto/shortcuts URLs
- [x] GitHub Actions workflow: unsigned IPA + release `ios-v1.0`
- [x] Lint on Linux; Playwright WebKit tests 21/21 passed (16 existing PWA tests + 5 native-bridge tests)
- [x] Zip: `publish/wonder-ios-native-src.zip` (no keys/secrets)

## Results
- Zip: `/workspace/wonder-ios-native/publish/wonder-ios-native-src.zip`
- sha256: see publish/wonder-ios-native-src.zip.sha256 (recomputed by scripts/package.sh)
- Suggested GitHub repo for the cloud Mac build: `ryankollar0/wonder-assistant-ios`
- Native app version **1.0**; bundled web layer **1.1**
- Nothing was pushed. Fourfold Fury was not touched.

## Verified on Linux
- Info.plist / PrivacyInfo / YAML / JSON / icon-1024 RGB / node --check on all bundled JS / Swift delimiter balance
- Playwright WebKit: 21 passed

## Could not verify without a Mac
- `xcodegen generate` and `xcodebuild` (no Xcode / iOS SDK here)
- Signing-free archive → `WonderAssistant-1.0-unsigned.ipa`
- Actual install via AltStore or Sideloadly, mic/speech permission prompts, on-device speech quality, local notifications while backgrounded, and `tel:` / `maps:` hand-off on a real iPhone
- `swiftc` is not installed; Swift was brace-checked only (UIKit would not typecheck on Linux anyway)

## Sideload reminder
Free Apple ID signing expires every 7 days. See `docs/SIDELOAD.md`.
