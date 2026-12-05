import Foundation

/// On-device GGUF generation through the linked llama.cpp xcframework.
final class LlamaEngine {
    static let shared = LlamaEngine()
    private let bridge = LlamaBridge()

    private init() {
        bridge.onEvent = { json in
            PilotNativeHost.shared.emit("llm", json)
        }
    }

    var busy: Bool { bridge.busy }

    /// The published llama.cpp xcframework is built for iOS 16.4. Older phones keep the JS brain and cloud.
    static var supported: Bool {
        if #available(iOS 16.4, *) { return true }
        return false
    }

    func generate(id: String, messagesJSON: String, maxTokens: Int, temperature: Double) {
        guard Self.supported else {
            PilotNativeHost.shared.emit("llm", DeviceInfoService.stringify([
                "type": "error", "id": id, "error": "load_failed",
                "msg": "On-device models need iOS 16.4 or later. This iPhone can still use my built-in answers, or a cloud key."
            ]))
            return
        }
        let active = UserDefaults.standard.string(forKey: "llm.active") ?? ""
        guard let model = ModelDownloadService.catalog.first(where: { $0.id == active }),
              model.kind == "chat",
              ModelDownloadService.shared.isPresent(active) else {
            PilotNativeHost.shared.emit("llm", DeviceInfoService.stringify([
                "type": "error", "id": id, "error": "load_failed",
                "msg": "Choose a downloaded chat model first. Qwen3 1.7B and 4B run on this iPhone."
            ]))
            return
        }
        bridge.generate(withId: id,
                        messagesJSON: messagesJSON,
                        modelPath: ModelDownloadService.shared.file(for: active).path,
                        maxTokens: Int32(max(1, min(1024, maxTokens))),
                        temperature: Float(temperature))
    }

    func stop() {
        bridge.stop()
    }
}
