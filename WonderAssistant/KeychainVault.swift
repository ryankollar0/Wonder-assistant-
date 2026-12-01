import Foundation
import Security

/// Sealed storage for PPVault and cloud keys. Values live in the Keychain, never in the app bundle.
enum KeychainVault {
    private static let service = "com.kollar.wonderassistant.vault"

    static func seal(key: String, value: String) -> String {
        let id = UUID().uuidString
        set("vault.\(key).\(id)", value)
        return "tk1:" + id
    }

    static func open(key: String, token: String) -> String? {
        if !token.hasPrefix("tk1:") { return token }
        let id = String(token.dropFirst(4))
        return get("vault.\(key).\(id)")
    }

    static func set(_ account: String, _ value: String) {
        let data = value.data(using: .utf8) ?? Data()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func remove(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
