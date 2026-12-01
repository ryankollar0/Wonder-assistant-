# Wonder Assistant iOS native 1.1 — progress

Started: 2026-12-01 11:54 America/New_York
Updated: 2026-12-01 12:05 America/New_York

## Goal
Make the native iOS app match Android Wonder Assistant 2.13 feature-for-feature where iOS allows. Bump to 1.1 / build 2. Do not push.

## Status
- [x] Synced Swift/workflow fixes from ryankollar0/Wonder-assistant- @ 3c13264 (Float speech rate, allowBluetoothHFP, project.yml resource sources, workflow packaging checks and tag recreate)
- [x] Write PARITY.md against Android 2.13
- [x] Reuse Android web assets so the UI matches (47 files, no apk/kws; ios-bridge.js first)
- [x] Native PilotNative prompt-bridge + Keychain vault + device/contacts/calendar/flashlight/clipboard/camera/cloud/models/App Intents
- [x] Friendly substitutions for iOS-forbidden features (`#iosLimitsCard`, honest update/wake/ability states)
- [x] Bump to 1.1, workflow tag ios-v1.1, IPA WonderAssistant-1.1-unsigned.ipa
- [x] Tests + lint (Playwright WebKit 9/9, parity-static 13/13, lint ok including node --check and plist/yaml/json)
- [x] Zip publish/wonder-ios-native-1.1-src.zip

## Notes
- Android 2.13 lives in /workspace/phonepilot, versionCode 24
- Never ship an API key. Sealed keys go in the Keychain.
- llama.cpp b12900 xcframework is fetched by the IPA workflow and linked for Qwen chat generation. Cloud SSE streams token by token. Offline vision stays pending.
- Nothing was pushed. Fourfold Fury was not touched.
- Needs a Mac: xcodegen + xcodebuild unsigned IPA, real-device permission prompts, linking llama.cpp if on-device generate is wanted, App Intent phrase syntax check on Xcode
