import UIKit

final class HapticService {
    static let shared = HapticService()

    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notify = UINotificationFeedbackGenerator()
    private let selection = UISelectionFeedbackGenerator()

    private init() {
        light.prepare()
        medium.prepare()
        notify.prepare()
    }

    func play(_ style: String) {
        DispatchQueue.main.async {
            switch style.lowercased() {
            case "medium":
                self.medium.impactOccurred()
            case "heavy":
                self.heavy.impactOccurred()
            case "success":
                self.notify.notificationOccurred(.success)
            case "warning":
                self.notify.notificationOccurred(.warning)
            case "error":
                self.notify.notificationOccurred(.error)
            case "selection":
                self.selection.selectionChanged()
            default:
                self.light.impactOccurred()
            }
        }
    }
}
