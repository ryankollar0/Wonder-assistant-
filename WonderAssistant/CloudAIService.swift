import Foundation

/// Optional cloud brain. The user's key is stored only in the Keychain. No key ships with the app.
final class CloudAIService {
    static let shared = CloudAIService()
    static let presets: [[String: String]] = [
        ["id": "xai", "label": "xAI Grok", "base": "https://api.x.ai/v1", "model": "grok-4.7", "proto": "openai", "keyAt": "console.x.ai"],
        ["id": "openai", "label": "OpenAI", "base": "https://api.openai.com/v1", "model": "gpt-6.2-sol", "proto": "openai", "keyAt": "platform.openai.com"],
        ["id": "anthropic", "label": "Anthropic Claude", "base": "https://api.anthropic.com/v1", "model": "claude-sonnet-5-5", "proto": "anthropic", "keyAt": "console.anthropic.com"],
        ["id": "gemini", "label": "Google Gemini", "base": "https://generativelanguage.googleapis.com/v1beta/openai", "model": "gemini-3.8-flash", "proto": "openai", "keyAt": "aistudio.google.com"],
        ["id": "openrouter", "label": "OpenRouter", "base": "https://openrouter.ai/api/v1", "model": "openrouter/auto", "proto": "openai", "keyAt": "openrouter.ai"],
        ["id": "custom", "label": "Other (OpenAI-compatible)", "base": "", "model": "", "proto": "openai", "keyAt": ""]
    ]

    var onDelta: ((String, String) -> Void)?
    var onDone: ((String) -> Void)?
    private var cancelId: String?
    private let lock = NSLock()
    private let ud = UserDefaults.standard

    private func keyring(_ name: String) -> String { "cloud." + name }
    private func getKey() -> String { KeychainVault.get(keyring("key")) ?? "" }
    private func setKey(_ v: String) { if v.isEmpty { KeychainVault.remove(keyring("key")) } else { KeychainVault.set(keyring("key"), v) } }
    private func getKeysJSON() -> String { KeychainVault.get(keyring("keys")) ?? "{}" }

    func stateJSON() -> String {
        let on = ud.bool(forKey: "cloud.on")
        let key = getKey()
        let hint: String
        if key.isEmpty { hint = "" }
        else if key.count > 8 { hint = "…" + String(key.suffix(4)) }
        else { hint = "…" }
        let base = ud.string(forKey: "cloud.base") ?? "https://api.openai.com/v1"
        let model = ud.string(forKey: "cloud.model") ?? "gpt-4o-mini"
        let provider = ud.string(forKey: "cloud.provider") ?? inferredProvider(base)
        let proto = provider == "anthropic" || (ud.string(forKey: "cloud.proto") == "anthropic") || base.contains("anthropic.com") ? "anthropic" : "openai"
        let presets = Self.presets.map { p -> [String: Any] in
            ["id": p["id"] ?? "", "label": p["label"] ?? "", "base": p["base"] ?? "", "model": p["model"] ?? "", "keyAt": p["keyAt"] ?? ""]
        }
        let obj: [String: Any] = [
            "on": on, "hasKey": !key.isEmpty, "keyHint": hint, "base": base, "model": model,
            "visionModel": ud.string(forKey: "cloud.vmodel") ?? "",
            "provider": provider, "protocol": proto,
            "stream": ud.object(forKey: "cloud.stream") as? Bool ?? true,
            "tools": ud.object(forKey: "cloud.tools") as? Bool ?? true,
            "ground": ud.bool(forKey: "cloud.ground"),
            "presets": presets, "usable": on && !key.isEmpty
        ]
        return DeviceInfoService.stringify(obj)
    }

    func config(_ json: String) -> String {
        let o = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] ?? [:]
        if let np = o["provider"] as? String, let preset = Self.presets.first(where: { $0["id"] == np }) {
            let op = ud.string(forKey: "cloud.provider") ?? inferredProvider(ud.string(forKey: "cloud.base") ?? "")
            if np != op {
                var keys = (try? JSONSerialization.jsonObject(with: Data((getKeysJSON()).utf8))) as? [String: Any] ?? [:]
                keys[op] = getKey()
                keys["_b_" + op] = ud.string(forKey: "cloud.base") ?? ""
                keys["_m_" + op] = ud.string(forKey: "cloud.model") ?? ""
                setKey((keys[np] as? String) ?? "")
                let newBase = (keys["_b_" + np] as? String)?.isEmpty == false ? keys["_b_" + np] as! String : (preset["base"] ?? "")
                let newModel = (keys["_m_" + np] as? String)?.isEmpty == false ? keys["_m_" + np] as! String : (preset["model"] ?? "")
                ud.set(newBase, forKey: "cloud.base")
                ud.set(newModel, forKey: "cloud.model")
                if let data = try? JSONSerialization.data(withJSONObject: keys), let s = String(data: data, encoding: .utf8) {
                    KeychainVault.set(keyring("keys"), s)
                }
            }
            ud.set(np, forKey: "cloud.provider")
            ud.set(preset["proto"] ?? "openai", forKey: "cloud.proto")
        }
        if let on = o["on"] as? Bool { ud.set(on, forKey: "cloud.on") }
        if let k = o["key"] as? String, !k.trimmingCharacters(in: .whitespaces).isEmpty { setKey(k.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if o["clearKey"] as? Bool == true { setKey(""); ud.set(false, forKey: "cloud.on") }
        if let b = o["base"] as? String {
            var base = b.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if base.isEmpty { base = "https://api.openai.com/v1" }
            if !base.contains("://") { base = "https://" + base }
            ud.set(base, forKey: "cloud.base")
        }
        if let m = o["model"] as? String {
            let model = m.trimmingCharacters(in: .whitespaces).isEmpty ? "gpt-4o-mini" : m.trimmingCharacters(in: .whitespaces)
            ud.set(model, forKey: "cloud.model")
        }
        if let v = o["visionModel"] as? String { ud.set(v.trimmingCharacters(in: .whitespaces), forKey: "cloud.vmodel") }
        for flag in ["stream", "tools", "ground"] {
            if let b = o[flag] as? Bool { ud.set(b, forKey: "cloud.\(flag)") }
        }
        return stateJSON()
    }

    func cancel(_ id: String) { cancelId = id }

    func request(id: String, reqJSON: String) {
        Task { [weak self] in
            await self?.run(id: id, reqJSON: reqJSON)
        }
    }

    func ask(id: String, msgs: String, maxTok: Int) {
        let req: [String: Any] = ["messages": (try? JSONSerialization.jsonObject(with: Data(msgs.utf8))) ?? [], "maxTok": maxTok, "stream": false]
        request(id: id, reqJSON: DeviceInfoService.stringify(req))
    }

    private func inferredProvider(_ base: String) -> String {
        for p in Self.presets where !(p["base"] ?? "").isEmpty && base.hasPrefix(p["base"] ?? "\u{0}") { return p["id"] ?? "custom" }
        return "custom"
    }

    private func run(id: String, reqJSON: String) async {
        func fail(_ error: String, _ msg: String) {
            onDone?(DeviceInfoService.stringify(["id": id, "ok": false, "error": error, "msg": msg]))
        }
        let key = getKey()
        let on = ud.bool(forKey: "cloud.on")
        if !on || key.isEmpty { fail("off", "Cloud AI is off."); return }
        let base = (ud.string(forKey: "cloud.base") ?? "https://api.openai.com/v1").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let model = ud.string(forKey: "cloud.model") ?? "gpt-4o-mini"
        let provider = ud.string(forKey: "cloud.provider") ?? inferredProvider(base)
        let anth = provider == "anthropic" || base.contains("anthropic.com")
        let q = (try? JSONSerialization.jsonObject(with: Data(reqJSON.utf8))) as? [String: Any] ?? [:]
        let messages = q["messages"] as? [Any] ?? []
        let stream = (q["stream"] as? Bool) ?? (ud.object(forKey: "cloud.stream") as? Bool ?? true)
        let maxTok = (q["maxTok"] as? Int) ?? 1024
        let path = anth ? "/messages" : "/chat/completions"
        guard let url = URL(string: base + path) else { fail("fail", "The AI request failed."); return }

        var body: [String: Any] = ["model": model, "stream": stream]
        if anth {
            var sys = ""
            var msgs: [[String: Any]] = []
            for m in messages {
                guard let d = m as? [String: Any] else { continue }
                let role = d["role"] as? String ?? "user"
                let content = d["content"] as? String ?? ""
                if role == "system" { sys += content; continue }
                msgs.append(["role": role == "assistant" ? "assistant" : "user", "content": content])
            }
            body["messages"] = msgs
            body["max_tokens"] = max(1, maxTok)
            if !sys.isEmpty { body["system"] = sys }
        } else {
            body["messages"] = messages
            body["max_tokens"] = maxTok
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 180
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if anth {
            req.setValue(key, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let t0 = Date()
        do {
            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            if cancelId == id { failDone(id, "cancel", "Cancelled."); return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code >= 400 {
                var errBody = ""
                for try await line in bytes.lines {
                    errBody += line
                    if errBody.count > 4000 { break }
                }
                failDone(id, "http", friendly(code, errBody))
                return
            }
            var acc = ""
            if stream {
                var raw = ""
                var sawSSE = false
                for try await line in bytes.lines {
                    if Task.isCancelled || cancelId == id {
                        failDone(id, "cancel", "Cancelled.")
                        return
                    }
                    if line.contains("data:") { sawSSE = true }
                    if sawSSE {
                        if let piece = piece(from: line, anthropic: anth) {
                            acc += piece
                            onDelta?(id, piece)
                        }
                    } else if raw.count < 2_000_000 {
                        raw += line
                        raw += "\n"
                    }
                }
                if !sawSSE { acc = parseOnce(raw, anthropic: anth) }
            } else {
                var raw = ""
                for try await line in bytes.lines {
                    if Task.isCancelled || cancelId == id {
                        failDone(id, "cancel", "Cancelled.")
                        return
                    }
                    if raw.count < 2_000_000 {
                        raw += line
                        raw += "\n"
                    }
                }
                acc = parseOnce(raw, anthropic: anth)
            }
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            onDone?(DeviceInfoService.stringify(["id": id, "ok": true, "text": acc, "ms": ms, "tools": [] as [Any]]))
        } catch {
            if cancelId == id { failDone(id, "cancel", "Cancelled."); return }
            failDone(id, "fail", "I couldn’t reach the AI service.")
        }
    }

    private func failDone(_ id: String, _ error: String, _ msg: String) {
        onDone?(DeviceInfoService.stringify(["id": id, "ok": false, "error": error, "msg": msg]))
    }

    private func friendly(_ code: Int, _ body: String) -> String {
        let low = body.lowercased()
        if code == 401 || low.contains("invalid") && low.contains("key") { return "The service refused this key. Check it, or try another provider." }
        if code == 429 { return "The service is busy or this key is out of credit. Try again in a moment." }
        if code >= 500 { return "The AI service had a problem. Try again in a moment." }
        return "I couldn’t reach the AI service."
    }

    private func parseOnce(_ text: String, anthropic: Bool) -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return text }
        if anthropic {
            if let content = obj["content"] as? [[String: Any]] {
                return content.compactMap { $0["text"] as? String }.joined()
            }
        }
        if let choices = obj["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any],
           let c = msg["content"] as? String { return c }
        return ""
    }

    /// One SSE `data:` line. Nil for comments, `[DONE]`, and events with no text.
    private func piece(from line: String, anthropic: Bool) -> String? {
        let s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("data:") else { return nil }
        let data = s.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if data.isEmpty || data == "[DONE]" { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any] else { return nil }
        if anthropic {
            if (obj["type"] as? String) == "content_block_delta",
               let delta = obj["delta"] as? [String: Any],
               let t = delta["text"] as? String, !t.isEmpty { return t }
            return nil
        }
        if let choices = obj["choices"] as? [[String: Any]],
           let delta = choices.first?["delta"] as? [String: Any],
           let t = delta["content"] as? String, !t.isEmpty { return t }
        return nil
    }
}
