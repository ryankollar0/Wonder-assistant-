import UIKit

enum ClipboardService {
    static func get() -> String { UIPasteboard.general.string ?? "" }
    static func set(_ text: String) -> Bool {
        UIPasteboard.general.string = text
        return true
    }
}
