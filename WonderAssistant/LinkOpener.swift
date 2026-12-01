import UIKit

/// Opens tel:, sms:, mailto:, maps:, shortcuts:// and ordinary http(s) URLs in the matching system app.
enum LinkOpener {
    static let externalSchemes: Set<String> = [
        "tel", "tels", "telprompt",
        "sms", "smsto", "mms",
        "mailto",
        "maps", "mapitem",
        "shortcuts",
        "facetime", "facetime-audio",
        "http", "https",
        "itms", "itms-apps",
        "calshow", "mobilenotes", "music", "weather"
    ]

    static func isExternalScheme(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return externalSchemes.contains(scheme)
    }

    @discardableResult
    static func open(_ url: URL) -> Bool {
        var opened = url
        if let scheme = url.scheme?.lowercased(), scheme == "maps" || scheme.hasPrefix("map") {
            if url.host == nil || url.absoluteString.contains("daddr=") {
                // Keep maps:// when possible; fall back to https://maps.apple.com below if open fails.
                opened = url
            }
        }
        guard let scheme = opened.scheme?.lowercased(), externalSchemes.contains(scheme) else {
            return false
        }
        var result = false
        let work = {
            if UIApplication.shared.canOpenURL(opened) {
                UIApplication.shared.open(opened, options: [:], completionHandler: nil)
                result = true
            } else if scheme == "maps", let fallback = mapsFallback(for: opened) {
                UIApplication.shared.open(fallback, options: [:], completionHandler: nil)
                result = true
            }
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.sync(execute: work)
        }
        return result
    }

    private static func mapsFallback(for url: URL) -> URL? {
        let raw = url.absoluteString
        if let range = raw.range(of: "maps://") {
            let rest = raw[range.upperBound...]
            return URL(string: "https://maps.apple.com/" + rest)
        }
        if let q = url.query {
            return URL(string: "https://maps.apple.com/?\(q)")
        }
        return URL(string: "https://maps.apple.com/")
    }
}
