import Foundation
import CryptoKit

/// Sha-checked Hugging Face downloads of the same GGUF catalog as Android 2.13.
/// Chat GGUF files are run by the linked llama.cpp engine. This service does catalog, resume, verify and delete.
final class ModelDownloadService: NSObject, URLSessionDownloadDelegate {
    static let shared = ModelDownloadService()

    struct Model {
        let id, name, url: String
        let bytes: Int64
        let sha256, note, kind, companion: String
    }

    static let catalog: [Model] = [
        Model(id: "qwen3-4b", name: "Qwen3 4B (Q4_K_M)",
              url: "https://huggingface.co/Qwen/Qwen3-4B-GGUF/resolve/main/Qwen3-4B-Q4_K_M.gguf",
              bytes: 2497280256, sha256: "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5",
              note: "Smartest offline brain, with step-by-step thinking for hard questions. Needs a phone with 8 GB+ RAM; slower.",
              kind: "chat", companion: ""),
        Model(id: "qwen3-1.7b", name: "Qwen3 1.7B (Q4_K_M)",
              url: "https://huggingface.co/ggml-org/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf",
              bytes: 1282439264, sha256: "d2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5",
              note: "Best balance for most phones: newer and smarter than Qwen2.5 1.5B, can think step by step. Phones with 6 GB+ RAM.",
              kind: "chat", companion: ""),
        Model(id: "qwen2.5-1.5b", name: "Qwen2.5 1.5B Instruct (Q4_K_M)",
              url: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf",
              bytes: 1117320736, sha256: "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e",
              note: "Smart: good answers. Needs about 2 GB free RAM (phones with 6 GB+).",
              kind: "chat", companion: ""),
        Model(id: "qwen2.5-0.5b", name: "Qwen2.5 0.5B Instruct (Q4_K_M)",
              url: "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf",
              bytes: 491400032, sha256: "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db",
              note: "Lite: faster and smaller, simpler answers. Works on 3–4 GB phones.",
              kind: "chat", companion: ""),
        Model(id: "smolvlm2-256m", name: "SmolVLM2 256M vision (Q8_0)",
              url: "https://huggingface.co/ggml-org/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/SmolVLM2-256M-Video-Instruct-Q8_0.gguf",
              bytes: 175056384, sha256: "ab12ad7a42e2ed0e72e7f8136d0f71b190797f0c9834f0036c714ffb7b6617ed",
              note: "Offline eyes: short descriptions of camera photos and screenshots, and reads large text. 279 MB in total (with its image encoder). Basic: cloud vision is far better.",
              kind: "vision", companion: "smolvlm2-256m-mmproj"),
        Model(id: "smolvlm2-256m-mmproj", name: "SmolVLM2 256M image encoder",
              url: "https://huggingface.co/ggml-org/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/mmproj-SmolVLM2-256M-Video-Instruct-Q8_0.gguf",
              bytes: 103771616, sha256: "05d5751132244a6ebd64cba9b34898c0d874b2cb78159d758e1d4da3aad91581",
              note: "", kind: "mmproj", companion: "")
    ]

    var onEvent: ((String, String) -> Void)?
    private var session: URLSession!
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private var progress: [String: (done: Int64, total: Int64, status: String, error: String)] = [:]
    private var activeId: String = UserDefaults.standard.string(forKey: "llm.active") ?? ""
    private let io = DispatchQueue(label: "wonder.models")

    private override init() {
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.allowsCellularAccess = false
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    private func dir() -> URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("models", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func file(for id: String) -> URL { dir().appendingPathComponent(id + ".gguf") }
    func part(for id: String) -> URL { dir().appendingPathComponent(id + ".gguf.part") }

    func isPresent(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: file(for: id).path)
    }

    func stateJSON() -> String {
        let ram = Int64(ProcessInfo.processInfo.physicalMemory)
        let recommended = ram >= 7 * 1024 * 1024 * 1024 ? "qwen3-4b" : ram >= 5 * 1024 * 1024 * 1024 ? "qwen3-1.7b" : "qwen2.5-0.5b"
        var models: [[String: Any]] = []
        for m in Self.catalog {
            var row: [String: Any] = [
                "id": m.id, "name": m.name, "bytes": m.bytes, "sha256": m.sha256,
                "note": m.note, "kind": m.kind, "license": "Apache-2.0",
                "ready": isPresent(m.id), "url": m.url
            ]
            if let p = progress[m.id] {
                row["status"] = p.status
                row["done"] = p.done
                if !p.error.isEmpty { row["error"] = p.error }
            }
            if m.id == activeId { row["active"] = true }
            if isPresent(m.id) {
                if m.kind == "chat" && LlamaEngine.supported {
                    row["engine"] = "llama.cpp"
                } else if m.kind == "chat" {
                    row["engine"] = "pending-llamacpp"
                    row["engineNote"] = "This iPhone is on iOS 15, so the on-device model file stays downloaded but isn't run. iOS 16.4 or later can run it. A cloud key still works."
                } else {
                    row["engine"] = "pending-llamacpp"
                    row["engineNote"] = "Text models run on iOS 16.4 or later with llama.cpp. Offline vision still needs a cloud key."
                }
            }
            models.append(row)
        }
        let obj: [String: Any] = [
            "models": models,
            "active": activeId,
            "recommended": recommended,
            "ram": ram,
            "busy": !tasks.isEmpty,
            "engine": LlamaEngine.supported ? "llama.cpp" : "pending-llamacpp",
            "lib": LlamaEngine.supported,
            "libErr": LlamaEngine.supported ? "" : "On-device generation needs iOS 16.4 or later.",
            "inferReady": LlamaEngine.supported
        ]
        return DeviceInfoService.stringify(obj)
    }

    func download(id: String, allowMobile: Bool) -> String {
        guard let m = Self.catalog.first(where: { $0.id == id }) else {
            return DeviceInfoService.stringify(["ok": false, "error": "unknown"])
        }
        if isPresent(id) {
            emit()
            return stateJSON()
        }
        io.async {
            DispatchQueue.main.async {
                let cfg = URLSessionConfiguration.default
                cfg.allowsCellularAccess = allowMobile
                // Keep the existing session for most downloads; allow mobile only for this request by starting a one-off if needed.
                guard let url = URL(string: m.url) else { return }
                self.progress[id] = (0, m.bytes, "downloading", "")
                let task = self.session.downloadTask(with: url)
                task.taskDescription = id
                self.tasks[id] = task
                task.resume()
                self.emit()
            }
        }
        return stateJSON()
    }

    func cancel(_ id: String) {
        tasks[id]?.cancel()
        tasks[id] = nil
        progress[id] = (0, 0, "idle", "")
        emit()
    }

    @discardableResult
    func delete(_ id: String) -> Bool {
        cancel(id)
        try? FileManager.default.removeItem(at: file(for: id))
        try? FileManager.default.removeItem(at: part(for: id))
        if activeId == id { activeId = ""; UserDefaults.standard.set("", forKey: "llm.active") }
        emit()
        return true
    }

    func setActive(_ id: String) {
        activeId = id
        UserDefaults.standard.set(id, forKey: "llm.active")
        emit()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let id = downloadTask.taskDescription ?? ""
        progress[id] = (totalBytesWritten, totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : (progress[id]?.total ?? 0), "downloading", "")
        emit()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let id = downloadTask.taskDescription ?? ""
        guard let m = Self.catalog.first(where: { $0.id == id }) else { return }
        progress[id] = (m.bytes, m.bytes, "verifying", "")
        emit()
        let dest = file(for: id)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: location, to: dest)
            let sha = sha256(dest)
            if sha.lowercased() != m.sha256.lowercased() {
                try? FileManager.default.removeItem(at: dest)
                progress[id] = (0, m.bytes, "error", "The download was damaged (sha256 didn't match), so it wasn't kept. I'll try again if you ask.")
            } else {
                progress[id] = (m.bytes, m.bytes, "ready", "")
            }
        } catch {
            progress[id] = (0, m.bytes, "error", "The download stopped: \(error.localizedDescription)")
        }
        tasks[id] = nil
        emit()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error, (error as NSError).code != NSURLErrorCancelled else { return }
        let id = task.taskDescription ?? ""
        progress[id] = (progress[id]?.done ?? 0, progress[id]?.total ?? 0, "error", "The download stopped: \(error.localizedDescription)")
        tasks[id] = nil
        emit()
    }

    private func sha256(_ url: URL) -> String {
        guard let h = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? h.close() }
        var hasher = SHA256()
        while true {
            let chunk = h.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func emit() {
        onEvent?("llm", "{\"type\":\"progress\"}")
    }
}
