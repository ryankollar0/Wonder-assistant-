// Static checks that the bundled web layer is Android 2.13 and the iOS shell is 1.1.
const fs = require('fs');
const path = require('path');
const root = path.join(__dirname, '..');
const R = (p) => fs.readFileSync(path.join(root, p), 'utf8');
let pass = 0, fail = 0;
const ok = (c, m) => { if (c) pass++; else { fail++; console.log('FAIL ' + m); } };

const html = R('WonderAssistant/WebApp/index.html');
const css = R('WonderAssistant/WebApp/style.css');
const app = R('WonderAssistant/WebApp/app.js');
const as = R('WonderAssistant/WebApp/assistant.js');
const host = R('WonderAssistant/PilotNativeHost.swift');
const models = R('WonderAssistant/ModelDownloadService.swift');
const yml = R('project.yml');
const wf = R('.github/workflows/build-ipa.yml');
const plist = R('WonderAssistant/Info.plist');
const intent = R('WonderAssistant/AskWonderIntent.swift');

ok(/ios-bridge\.js/.test(html), 'index loads ios-bridge.js before vaultls');
ok(/id="aiIntro"/.test(html) && /id="aiIntroModels"/.test(html) && /1\.3 GB/.test(html) && /279 MB/.test(html), 'welcome card + model sizes');
ok(['monitor', 'controls', 'voice', 'assistant', 'autopilot', 'setup'].every((t) => new RegExp('data-tab="' + t + '"').test(html)), 'six Android tabs');
ok(/focus-visible/.test(css) && /prefers-reduced-motion/.test(css), 'a11y CSS polish');
ok(/function friendly/.test(R('WonderAssistant/WebApp/brain_ui.js')), 'friendly cloud errors');
ok(/7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5/.test(models)
  && /d2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5/.test(models)
  && /ab12ad7a42e2ed0e72e7f8136d0f71b190797f0c9834f0036c714ffb7b6617ed/.test(models), 'Android sha256 catalog');
ok(/MARKETING_VERSION: "1\.2"/.test(yml) && /CURRENT_PROJECT_VERSION: 3/.test(yml) && /iOS: "15\.0"/.test(yml), 'version 1.2 build 3, iOS 15');
ok(/WonderAssistant-1\.2-unsigned\.ipa/.test(wf) && /ios-v1\.2/.test(wf) && /Assets\.car/.test(wf) && /MinimumOSVersion/.test(wf) && /cleanup-tag/.test(wf), 'workflow 1.2 + packaging checks');
ok(/NSMicrophoneUsageDescription/.test(plist) && /NSSpeechRecognitionUsageDescription/.test(plist) && /NSContactsUsageDescription/.test(plist) && /NSRemindersUsageDescription/.test(plist), 'usage strings');
ok(/AskWonderIntent/.test(intent) && /Hey Wonder/.test(intent), 'Siri App Intent');
ok(/KeychainVault/.test(host) && /ContactsService/.test(host) && /FlashlightService/.test(host) && /CloudAIService/.test(host), 'native bridges wired');
ok(!/sk-ant-[A-Za-z0-9]{20}|xai-[A-Za-z0-9]{20}|AIza[0-9A-Za-z_-]{30}/.test(html + app + as + host), 'no shipped API key');
ok(!fs.existsSync(path.join(root, 'WonderAssistant/WebApp/appshell/shell.apk')), 'no Android APK in the bundle');

console.log(`parity-static: ${pass}/${pass + fail}`);
process.exit(fail ? 1 : 0);
