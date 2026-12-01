import Contacts
import Foundation

enum ContactsService {
    static func authorized() -> Bool {
        CNContactStore.authorizationStatus(for: .contacts) == .authorized
    }

    static func request(_ done: @escaping (Bool) -> Void) {
        let store = CNContactStore()
        store.requestAccess(for: .contacts) { ok, _ in
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// Same shape as Android: [{name, number, type, primary}] or the literal string "null" if not allowed.
    static func listJSON() -> String {
        guard authorized() else { return "null" }
        let store = CNContactStore()
        let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
        let req = CNContactFetchRequest(keysToFetch: keys)
        var arr: [[String: Any]] = []
        do {
            try store.enumerateContacts(with: req) { contact, stop in
                let name = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                if contact.phoneNumbers.isEmpty {
                    return
                }
                for (i, phone) in contact.phoneNumbers.enumerated() {
                    let type = CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: phone.label ?? CNLabelPhoneNumberMobile)
                    arr.append([
                        "name": name.isEmpty ? phone.value.stringValue : name,
                        "number": phone.value.stringValue,
                        "type": type,
                        "primary": i == 0
                    ])
                    if arr.count >= 5000 { stop.pointee = true }
                }
            }
        } catch {
            return "null"
        }
        return (try? String(data: JSONSerialization.data(withJSONObject: arr), encoding: .utf8)) ?? "[]"
    }
}
