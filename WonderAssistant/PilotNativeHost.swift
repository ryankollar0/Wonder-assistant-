import AVFoundation
import Foundation
import UIKit
import UserNotifications
import WebKit

/// Synchronous PilotNative / PPVault bridge (prompt) plus Android-style PP.cb events.
final class PilotNativeHost: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    static let shared = PilotNativeHost()

    weak var webView: WKWebView?
    weak var presenter: UIViewController?

    var pendingHeard: String?
    var pendingTab: String?
    private var listenMode = "command"
    private var talkBackOn = true
    private var photoContinuation: ((String) -> Void)?

    static let noSettings = "On iPhone I can’t change that system setting. I can open a Siri Shortcut you already made, or walk you through it in Settings."
    static let noWake = "iPhone doesn’t let a sideloaded app listen for “Hey Wonder” in the background. Say “Hey Siri, ask Wonder …”, or tap the mic while this app is open."
    static let noNotif = "I can’t read or change other apps’ notifications on iPhone."
    static let noA11y = "I can’t control other apps or the system UI on iPhone."
    static let noCreator = "I can’t build or install Android apps on iPhone."

    private override init() {
        super.init()
        SpeechRecognizerService.shared.onAndroidEvent = { [weak self] ev in self?.forwardSpeech(ev) }
        SpeechSynthesizerService.shared.onAndroidEvent = { [weak self] ev in self?.forwardTTS(ev) }
        CloudAIService.shared.onDelta = { [weak self] id, text in
            self?.emit("cloudDelta", DeviceInfoService.stringify(["id": id, "text": text]))
        }
        CloudAIService.shared.onDone = { [weak self] json in self?.emit("cloud", json) }
        ModelDownloadService.shared.onEvent = { [weak self] ev, json in self?.emit(ev, json) }
    }

    func attach(webView: WKWebView, presenter: UIViewController) {
        self.webView = webView
        self.presenter = presenter
        SpeechRecognizerService.shared.emitter = nil
        SpeechSynthesizerService.shared.emitter = nil
        NotificationService.shared.emitter = nil
    }

    /// Handle a `prompt(..., "wonder-native")` payload. Returns `{"v": ...}` JSON.
    func handle(_ raw: String) -> String {
        let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any]
        let name = obj?["name"] as? String ?? ""
        let args = obj?["args"] as? [Any] ?? []
        let value = dispatch(name, args)
        return DeviceInfoService.stringify(["v": value as Any])
    }

    func emit(_ event: String, _ json: String) {
        let ev = Self.jsonQuote(event)
        let js = "window.PP&&PP.cb(\(ev),\(Self.jsonQuote(json)));"
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    static func jsonQuote(_ s: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: [s], options: [])
        let wrapped = data.flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return String(wrapped.dropFirst().dropLast())
    }

    // MARK: - dispatch

    func dispatch(_ name: String, _ args: [Any]) -> Any {
        switch name {
        case "_vaultSeal": return KeychainVault.seal(key: str(args, 0), value: str(args, 1))
        case "_vaultOpen": return KeychainVault.open(key: str(args, 0), token: str(args, 1)) ?? NSNull()

        case "status":
            return patchedStatus()
        case "version": return "1.2"
        case "usage": return "null"
        case "apps": return "[]"
        case "contacts": return ContactsService.listJSON()
        case "call":
            let n = str(args, 0)
            let ok = LinkOpener.open(URL(string: "tel:\(n)") ?? URL(string: "tel:")!)
            return ok ? "dialer" : "failed"
        case "sms", "smsTo":
            let n = str(args, 0), body = str(args, 1)
            var url = "sms:\(n)"
            if !body.isEmpty { url += "&body=\(body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? body)" }
            return LinkOpener.open(URL(string: url) ?? URL(string: "sms:")!) ? "compose" : "failed"
        case "openApp":
            return false
        case "openUrl", "webSearch":
            let q = str(args, 0)
            let url = name == "webSearch" ? "https://duckduckgo.com/?q=\(q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q)" : q
            return LinkOpener.open(URL(string: url) ?? URL(string: "https://duckduckgo.com")!)
        case "navigate":
            let place = str(args, 0).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? str(args, 0)
            if !LinkOpener.open(URL(string: "maps://?daddr=\(place)")!) {
                return LinkOpener.open(URL(string: "https://maps.apple.com/?daddr=\(place)")!)
            }
            return true

        case "alarm":
            return scheduleClock(hour: int(args, 0), minute: int(args, 1), label: str(args, 2, "Alarm"))
        case "timer":
            return scheduleTimer(seconds: int(args, 0), label: str(args, 1, "Timer"))
        case "showAlarms":
            return LinkOpener.open(URL(string: "shortcuts://") ?? URL(string: "https://www.icloud.com")!) || true

        case "torch":
            let on = bool(args, 0)
            let ok = FlashlightService.set(on)
            emit("torch", "{\"on\":\(on && ok)}")
            return ok

        case "setVolume", "adjustVolume", "mute":
            return Self.noSettings
        case "brightness":
            let level = int(args, 0)
            DispatchQueue.main.async { UIScreen.main.brightness = max(0, min(1, CGFloat(level) / 255.0)) }
            return "app-only"
        case "rotationLock", "dnd", "ringer", "wifi", "bluetooth":
            return Self.noSettings
        case "panel":
            _ = LinkOpener.open(URL(string: UIApplication.openSettingsURLString)!)
            return true
        case "grant":
            return requestGrant(str(args, 0))
        case "requestPerms":
            _ = requestGrant("mic")
            ContactsService.request { _ in }
            EventKitService.requestReminders { _ in }
            NotificationService.shared.requestPermission()
            return NSNull()

        case "speak", "speakMore":
            let text = str(args, 0)
            let id = str(args, 1)
            SpeechSynthesizerService.shared.currentUtteranceId = id
            SpeechSynthesizerService.shared.speak(text: text, rate: 1.02, pitch: 1, lang: "en-US")
            return NSNull()
        case "stopSpeaking":
            SpeechSynthesizerService.shared.stop()
            return NSNull()
        case "talkBack": return talkBackOn
        case "talkBackSet": return talkBackOn
        case "setTalkBack":
            talkBackOn = bool(args, 0)
            if !talkBackOn { SpeechSynthesizerService.shared.stop() }
            return "ok"
        case "screenReaderOn": return UIAccessibility.isVoiceOverRunning
        case "voiceList":
            let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }.prefix(20).map { v -> [String: Any] in
                ["name": v.name, "locale": v.language, "lang": "English", "quality": 400, "network": false, "installed": true]
            }
            return DeviceInfoService.stringify(Array(voices))
        case "voiceGet": return DeviceInfoService.stringify(["voice": "Samantha", "rate": 1, "pitch": 1])
        case "voiceSet", "voicePreview", "voiceRender": return NSNull()
        case "voiceInstall", "voiceTtsSettings": return false
        case "voiceDiag": return "{\"ready\":true,\"speaking\":false}"
        case "listen":
            listenMode = str(args, 0, "command")
            SpeechRecognizerService.shared.start(continuous: listenMode != "command", lang: "en-US")
            return NSNull()
        case "stopListening":
            SpeechRecognizerService.shared.stop()
            return NSNull()
        case "setWake", "setListenLoop", "armFollowUp", "endFollowUp", "setBgListen":
            return NSNull()
        case "voicePolicy":
            return DeviceInfoService.stringify(["wake": false, "bg": false, "reason": Self.noWake])
        case "bgState":
            return DeviceInfoService.stringify(["bg": false, "mode": "off", "wake": false, "reason": Self.noWake])
        case "wakeInfo":
            return DeviceInfoService.stringify(["phrase": "hey wonder", "btForced": false, "window": 0, "siri": "Hey Siri, ask Wonder …"])

        case "copyText": return ClipboardService.set(str(args, 0))
        case "vibrate":
            HapticService.shared.play(int(args, 0) >= 40 ? "medium" : "light")
            return NSNull()
        case "onWifi": return DeviceInfoService.shared.onWifi()
        case "isLocked": return false
        case "overlayOk": return false
        case "powerSave": return ProcessInfo.processInfo.isLowPowerModeEnabled
        case "uiPrefs":
            let dark = presenter?.traitCollection.userInterfaceStyle == .dark || UITraitCollection.current.userInterfaceStyle == .dark
            return DeviceInfoService.stringify(["systemDark": dark, "fontScale": UIFont.preferredFont(forTextStyle: .body).pointSize / 17.0, "textZoom": 100])
        case "setThemeColors":
            // Status bar is handled by the web view background.
            return NSNull()
        case "settingsAll", "settingsPatch": return "{}"
        case "takeTab":
            let t = pendingTab; pendingTab = nil; return t ?? NSNull()
        case "takeHeard":
            let t = pendingHeard; pendingHeard = nil; return t ?? NSNull()

        case "cloudState": return CloudAIService.shared.stateJSON()
        case "cloudConfig": return CloudAIService.shared.config(str(args, 0, "{}"))
        case "cloudAsk":
            CloudAIService.shared.ask(id: str(args, 0), msgs: str(args, 1), maxTok: int(args, 2, 1024))
            return NSNull()
        case "cloudStream":
            CloudAIService.shared.request(id: str(args, 0), reqJSON: str(args, 1, "{}"))
            return NSNull()
        case "cloudCancel":
            CloudAIService.shared.cancel(str(args, 0))
            return NSNull()

        case "llmState", "llmInfo": return ModelDownloadService.shared.stateJSON()
        case "llmDownload":
            return ModelDownloadService.shared.download(id: str(args, 0), allowMobile: bool(args, 1))
        case "llmCancel":
            ModelDownloadService.shared.cancel(str(args, 0)); return NSNull()
        case "llmDelete":
            return ModelDownloadService.shared.delete(str(args, 0))
        case "llmActive", "llmAdopt":
            ModelDownloadService.shared.setActive(str(args, 0)); return NSNull()
        case "llmBusy": return LlamaEngine.shared.busy
        case "llmGenerate":
            LlamaEngine.shared.generate(id: str(args, 0), messagesJSON: str(args, 1, "[]"), maxTokens: int(args, 2, 256), temperature: double(args, 3, 0.6))
            return NSNull()
        case "llmStop":
            LlamaEngine.shared.stop()
            return NSNull()
        case "llmVision":
            emit("llm", DeviceInfoService.stringify([
                "type": "error", "id": str(args, 0), "error": "load_failed",
                "msg": "Offline vision isn't available on this iPhone yet. Qwen3 text models run on the device."
            ]))
            return NSNull()

        case "neuralState": return "{\"models\":[]}"
        case "ability":
            return ability(str(args, 0), str(args, 1, "{}"))
        case "abilityAsync":
            let id = str(args, 0), name = str(args, 1), a = str(args, 2, "{}")
            DispatchQueue.main.async { self.emit("ability", DeviceInfoService.stringify(["id": id, "ok": true, "result": self.ability(name, a)])) }
            return NSNull()

        case "openPerms":
            _ = LinkOpener.open(URL(string: UIApplication.openSettingsURLString)!)
            return true
        case "requestNotifications":
            NotificationService.shared.requestPermission(); return NSNull()

        case "updateState":
            return DeviceInfoService.stringify([
                "current": "1.2", "currentCode": 3, "auto": false, "state": "sideload",
                "detail": "This iPhone app is sideloaded. Download a new IPA and refresh it in AltStore or Sideloadly."
            ])
        case "checkUpdate":
            emit("update", DeviceInfoService.stringify(["state": "sideload", "detail": "Get the latest IPA and refresh it in AltStore or Sideloadly. I can’t install an update myself on iPhone."]))
            return NSNull()
        case "setAutoUpdate", "allowInstalls", "setUpdateBase": return false

        case "healthCheck", "diagSummary": return "{\"ok\":true,\"notes\":\"iOS 1.2, minimum iOS 15\"}"
        case "diagReport": return "Wonder Assistant iOS 1.2\n"
        case "diagClear", "diagCrashTest", "healthNet": return NSNull()

        case "navState":
            return DeviceInfoService.stringify(["ok": false, "msg": Self.noA11y, "siri": "Hey Siri, ask Wonder …"])
        case "navFix", "navOpen", "navKeep", "navOff", "navAdb": return Self.noA11y
        case "notifications", "globalAction", "screenRead", "screenAct", "agentRun", "agentStop", "agentConfirm", "agentState", "watchStart", "watchStop", "takeWatch":
            return name.hasPrefix("agent") || name.hasPrefix("watch") || name == "screenRead" || name == "screenAct" ? Self.noA11y : "[]"
        case "bubbleState": return DeviceInfoService.stringify(["on": false, "msg": "iPhone can’t show a bubble over other apps. Use this app’s Voice tab instead."])
        case "setBubble", "setBubbleHideFull", "openMiniPanel": return false
        case "headlessState": return "{\"on\":false}"
        case "toBackground", "fromBackground", "unlock": return false

        case "mailConfig", "mailSave", "mailReviewGet", "mailRules":
            return DeviceInfoService.stringify(["ok": false, "msg": "Mail cleanup isn’t on iPhone yet. I can open the Mail app for you."])
        case "mailTest", "mailScan", "mailReviewSet", "mailRulesSet", "mailTrashReview", "mailUndo", "mailNotifyReview", "mailClearNotice", "mailKeepAll", "mailSchedule", "mailAutoSet", "mailForget":
            return NSNull()
        case "mailOpenReview": return false

        case "crSave", "crList", "crGet", "crExport", "crState", "crInstall", "crKey":
            return name == "crList" ? "[]" : DeviceInfoService.stringify(["ok": false, "error": "ios", "msg": Self.noCreator])
        case "crPreview", "crShare", "crDelete", "crLaunch": return false

        case "media", "mediaCmd", "nowPlaying", "mediaAccess", "playMusic", "musicGuard", "setMusicMode", "musicTest":
            return name == "nowPlaying" ? "{}" : "unsupported"
        case "intent", "installed", "storePage":
            if name == "storePage" { return LinkOpener.open(URL(string: "https://apps.apple.com")!) }
            return false

        case "logAction", "autoLogVoice": return NSNull()
        case "bgPickPhoto":
            pickPhoto(); return true
        case "bgPhoto": return ""
        case "bgClearPhoto": return true

        case "routines": return "[]"
        case "addRoutine": return false
        case "removeRoutine": return NSNull()
        case "autoState": return "{\"on\":false}"
        case "autoSetOn", "autoPause", "autoSet", "autoClearLog", "autoTick", "autoAskedBattery": return NSNull()
        case "autoLog": return "[]"
        case "autoFix", "selfRepair": return false
        case "selfModel", "selfCheck", "selfSimulate", "autoSimulate": return "{}"
        case "selfPrefs": return NSNull()
        case "setLearning", "resetTuning", "nightMode": return NSNull()
        case "learnedTuning", "exportLearned": return "{}"
        case "answerBg", "setAnswerBg": return false
        case "whyOpened": return "user"
        case "webSimulate", "webLookup", "webGround", "bgSimulate", "bgSimulateEv", "simRoute", "bgPause", "bgDebugPhoto", "debugServiceSay":
            return NSNull()
        case "noiseState": return "{}"
        case "noiseMeter", "calibrateNoise", "recordWakeSample", "clearWakeSamples", "enrollVoice", "clearVoice", "setNoise", "notForMe", "wasForMe":
            return NSNull()
        case "cvList": return "[]"
        case "cvSave", "cvRename", "cvDuplicate", "cvDelete", "cvUse", "cvExportText", "cvImportText", "cvExport", "cvImport", "cvShare", "clipPick", "clipInfo", "clipPreview", "clipBuild", "clipPlay", "clipGreeting", "clipLast", "clipLoadDebug":
            return name == "clipInfo" || name == "clipLast" ? "{}" : false
        case "talkFaceState": return "{\"on\":true}"
        case "talkFaceSet": return NSNull()
        case "openSettingsOverlay":
            pendingTab = "setup"
            return true

        default:
            return NSNull()
        }
    }

    // MARK: - helpers

    private func patchedStatus() -> String {
        var obj = (try? JSONSerialization.jsonObject(with: Data(DeviceInfoService.shared.statusJSON().utf8))) as? [String: Any] ?? [:]
        var grants = obj["grants"] as? [String: Any] ?? [:]
        grants["mic"] = AVAudioSession.sharedInstance().recordPermission == .granted
        grants["contacts"] = ContactsService.authorized()
        grants["speechAvailable"] = true
        grants["tts"] = true
        obj["grants"] = grants
        return DeviceInfoService.stringify(obj)
    }

    private func scheduleTimer(seconds: Int, label: String) -> Bool {
        let ms = max(1, seconds)
        NotificationService.shared.schedule([
            "id": "timer-\(Date().timeIntervalSince1970)",
            "title": "Wonder Assistant",
            "body": "Your \(label) is up.",
            "interval": Double(ms)
        ])
        return true
    }

    private func scheduleClock(hour: Int, minute: Int, label: String) -> Bool {
        var c = DateComponents(); c.hour = hour; c.minute = minute
        var date = Calendar.current.nextDate(after: Date(), matching: c, matchingPolicy: .nextTime) ?? Date().addingTimeInterval(60)
        let interval = max(1, date.timeIntervalSinceNow)
        NotificationService.shared.schedule([
            "id": "alarm-\(hour)-\(minute)-\(Int(Date().timeIntervalSince1970))",
            "title": "Wonder Assistant",
            "body": label,
            "interval": interval
        ])
        _ = EventKitService.addReminder(title: label, date: date)
        return true
    }

    private func requestGrant(_ what: String) -> Bool {
        switch what {
        case "mic", "speech":
            AVAudioSession.sharedInstance().requestRecordPermission { _ in }
            return true
        case "contacts":
            ContactsService.request { _ in }; return true
        case "calendar", "reminders":
            EventKitService.requestReminders { _ in }
            EventKitService.requestCalendar { _ in }
            return true
        case "notifications":
            NotificationService.shared.requestPermission(); return true
        default:
            _ = LinkOpener.open(URL(string: UIApplication.openSettingsURLString)!)
            return false
        }
    }

    private func ability(_ name: String, _ argsJSON: String) -> String {
        let a = (try? JSONSerialization.jsonObject(with: Data(argsJSON.utf8))) as? [String: Any] ?? [:]
        switch name {
        case "clip_get": return DeviceInfoService.stringify(["ok": true, "text": ClipboardService.get()])
        case "clip_set":
            let t = a["text"] as? String ?? a["clip"] as? String ?? ""
            return DeviceInfoService.stringify(["ok": ClipboardService.set(t)])
        case "storage": return DeviceInfoService.stringify(["ok": true, "storage": DeviceInfoService.shared.storage()])
        case "shortcut":
            let n = a["name"] as? String ?? a["shortcut"] as? String ?? ""
            let url = URL(string: "shortcuts://run-shortcut?name=\(n.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? n)")
            let ok = url != nil && LinkOpener.open(url!)
            return DeviceInfoService.stringify(["ok": ok, "msg": ok ? "Opening Shortcuts." : Self.noSettings])
        case "look", "photo":
            DispatchQueue.main.async { self.pickPhoto(camera: name == "look") }
            return DeviceInfoService.stringify(["ok": true, "pending": true])
        case "open_perms":
            _ = LinkOpener.open(URL(string: UIApplication.openSettingsURLString)!)
            return DeviceInfoService.stringify(["ok": true])
        case "notif_list", "notif_reply", "notif_dismiss":
            return DeviceInfoService.stringify(["ok": false, "error": "ios", "msg": Self.noNotif])
        default:
            return DeviceInfoService.stringify(["ok": false, "error": "ios", "msg": "I can’t do “\(name)” on iPhone the way I can on Android."])
        }
    }

    private func pickPhoto(camera: Bool = false) {
        guard let presenter = presenter else { return }
        let p = UIImagePickerController()
        p.delegate = self
        p.sourceType = camera && UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        presenter.present(p, animated: true)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        emit("bg_photo", "{\"ok\":false,\"cancelled\":true}")
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let img = (info[.originalImage] as? UIImage)
        if let img = img, let data = img.jpegData(compressionQuality: 0.85) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("wonder-look.jpg")
            try? data.write(to: url)
            emit("bg_photo", DeviceInfoService.stringify(["ok": true, "path": url.path, "size": "\(Int(img.size.width))x\(Int(img.size.height))"]))
            emit("ability", DeviceInfoService.stringify(["ok": true, "path": url.path, "op": "look"]))
        } else {
            emit("bg_photo", "{\"ok\":false}")
        }
    }

    private func forwardSpeech(_ ev: [String: Any]) {
        let type = ev["type"] as? String ?? ""
        var a: [String: Any] = ["mode": listenMode]
        if type == "speech.start" { a["type"] = "ready" }
        else if type == "speech.interim" { a["type"] = "partial"; a["text"] = ev["text"] ?? "" }
        else if type == "speech.result" { a["type"] = "final"; a["text"] = ev["text"] ?? ""; a["alts"] = [ev["text"] ?? ""] }
        else if type == "speech.end" { a["type"] = "end" }
        else if type == "speech.error" { a["type"] = "error"; a["code"] = 9; a["error"] = ev["error"] ?? "" }
        else { return }
        emit("speech", DeviceInfoService.stringify(a))
    }

    private func forwardTTS(_ ev: [String: Any]) {
        let type = ev["type"] as? String ?? ""
        if type == "tts.start" {
            emit("voice", DeviceInfoService.stringify(["ev": "speak_start", "d": ["text": ev["text"] ?? ""]]))
        } else if type == "tts.word" {
            emit("voice", DeviceInfoService.stringify(["ev": "word", "d": ev]))
        } else if type == "tts.end" {
            let id = ev["utteranceId"] as? String ?? SpeechSynthesizerService.shared.currentUtteranceId
            emit("voice", DeviceInfoService.stringify(["ev": "speak_done", "d": [:]]))
            emit("ttsDone", DeviceInfoService.stringify(["id": id]))
        }
    }

    private func str(_ a: [Any], _ i: Int, _ d: String = "") -> String {
        guard i < a.count else { return d }
        if let s = a[i] as? String { return s }
        if a[i] is NSNull { return d }
        return String(describing: a[i])
    }
    private func int(_ a: [Any], _ i: Int, _ d: Int = 0) -> Int {
        guard i < a.count else { return d }
        if let n = a[i] as? Int { return n }
        if let n = a[i] as? Double { return Int(n) }
        if let n = a[i] as? NSNumber { return n.intValue }
        if let s = a[i] as? String, let n = Int(s) { return n }
        return d
    }
    private func double(_ a: [Any], _ i: Int, _ d: Double) -> Double {
        guard i < a.count else { return d }
        if let n = a[i] as? Double { return n }
        if let n = a[i] as? Int { return Double(n) }
        if let n = a[i] as? NSNumber { return n.doubleValue }
        if let s = a[i] as? String, let n = Double(s) { return n }
        return d
    }
    private func bool(_ a: [Any], _ i: Int) -> Bool {
        guard i < a.count else { return false }
        if let b = a[i] as? Bool { return b }
        if let n = a[i] as? NSNumber { return n.boolValue }
        if let s = a[i] as? String { return s == "true" || s == "1" }
        return false
    }
}
