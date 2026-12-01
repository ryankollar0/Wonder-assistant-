import Foundation
import WebKit

/// JS ↔ native message hub. The web layer posts dictionaries to `webkit.messageHandlers.wonder`,
/// and native calls `window.__wonderNativeEvent({...})` for callbacks.
final class NativeBridge: NSObject, WKScriptMessageHandler {
    static let handlerName = "wonder"

    weak var webView: WKWebView?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == Self.handlerName else { return }
        let body: [String: Any]
        if let dict = message.body as? [String: Any] {
            body = dict
        } else if let text = message.body as? String,
                  let data = text.data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            body = dict
        } else {
            return
        }
        handle(body)
    }

    func handle(_ body: [String: Any]) {
        let type = (body["type"] as? String) ?? ""
        switch type {
        case "ready":
            emit(["type": "ready", "version": "1.0"])
        case "speech.start":
            let continuous = bool(body["continuous"])
            let lang = (body["lang"] as? String) ?? "en-US"
            SpeechRecognizerService.shared.start(continuous: continuous, lang: lang)
        case "speech.stop":
            SpeechRecognizerService.shared.stop()
        case "tts.speak":
            let text = (body["text"] as? String) ?? ""
            let rate = cgFloat(body["rate"], fallback: 1.02)
            let pitch = cgFloat(body["pitch"], fallback: 1)
            let lang = (body["lang"] as? String) ?? "en-US"
            SpeechSynthesizerService.shared.speak(text: text, rate: rate, pitch: pitch, lang: lang)
        case "tts.stop":
            SpeechSynthesizerService.shared.stop()
        case "haptic":
            HapticService.shared.play((body["style"] as? String) ?? "light")
        case "notify.request":
            NotificationService.shared.requestPermission()
        case "notify.status":
            NotificationService.shared.reportStatus()
        case "notify.schedule":
            NotificationService.shared.schedule(body)
        case "notify.cancel":
            NotificationService.shared.cancel(id: string(body["id"]))
        case "notify.cancelAll":
            NotificationService.shared.cancelAll()
        case "notify.now":
            NotificationService.shared.presentNow(body)
        case "open":
            if let raw = body["url"] as? String, let url = URL(string: raw) {
                let ok = LinkOpener.open(url)
                emit(["type": "open.result", "url": raw, "ok": ok])
            }
        default:
            NSLog("Wonder Assistant: unknown bridge message \(type)")
        }
    }

    func emit(_ event: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: event, options: []),
              let json = String(data: data, encoding: .utf8) else { return }
        let js = "window.__wonderNativeEvent&&window.__wonderNativeEvent(\(json));"
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func bool(_ value: Any?) -> Bool {
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        if let s = value as? String { return s == "true" || s == "1" }
        return false
    }

    private func cgFloat(_ value: Any?, fallback: CGFloat) -> CGFloat {
        if let n = value as? NSNumber { return CGFloat(truncating: n) }
        if let d = value as? Double { return CGFloat(d) }
        if let s = value as? String, let d = Double(s) { return CGFloat(d) }
        return fallback
    }

    private func string(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }
}
