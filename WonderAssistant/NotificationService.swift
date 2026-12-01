import Foundation
import UserNotifications

/// Local notifications for timers and reminders. Works while the app is backgrounded or closed.
/// Does not use remote (APNs) push, so a free Apple ID sideload can still show them.
final class NotificationService {
    static let shared = NotificationService()

    weak var emitter: NativeBridge?
    private let center = UNUserNotificationCenter.current()

    private init() {}

    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            let status: String
            if let error = error {
                status = "denied"
                NSLog("Wonder Assistant: notification permission error: \(error.localizedDescription)")
            } else {
                status = granted ? "granted" : "denied"
            }
            self.emitter?.emit(["type": "notify.permission", "status": status, "granted": granted])
            self.reportStatus()
        }
    }

    func reportStatus() {
        center.getNotificationSettings { settings in
            let status: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                status = "granted"
            case .denied:
                status = "denied"
            default:
                status = "default"
            }
            self.emitter?.emit(["type": "notify.permission", "status": status])
        }
    }

    func schedule(_ body: [String: Any]) {
        let id = string(body["id"], fallback: UUID().uuidString)
        let title = string(body["title"], fallback: "Wonder Assistant")
        let text = string(body["body"], fallback: "Reminder")
        var interval: TimeInterval = 0
        if let n = body["interval"] as? NSNumber {
            interval = n.doubleValue
        } else if let n = body["interval"] as? Double {
            interval = n
        }
        if interval <= 0, let at = number(body["at"]) {
            interval = max(1, (at / 1000.0) - Date().timeIntervalSince1970)
        }
        interval = max(1, interval)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        content.sound = .default
        content.threadIdentifier = "wonder-reminders"
        content.userInfo = ["id": id, "title": title, "body": text]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request) { error in
            if let error = error {
                self.emitter?.emit(["type": "notify.error", "id": id, "error": error.localizedDescription])
            } else {
                self.emitter?.emit(["type": "notify.scheduled", "id": id, "interval": interval])
            }
        }
    }

    func presentNow(_ body: [String: Any]) {
        let id = string(body["tag"] ?? body["id"], fallback: UUID().uuidString)
        let content = UNMutableNotificationContent()
        content.title = string(body["title"], fallback: "Wonder Assistant")
        content.body = string(body["body"], fallback: "")
        content.sound = .default
        content.userInfo = ["id": id, "title": content.title, "body": content.body]
        // 0.2s is the soonest reliable time-interval trigger for an immediate banner.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.2, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }

    func cancel(id: String) {
        guard !id.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
        emitter?.emit(["type": "notify.cancelled", "id": id])
    }

    func cancelAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        emitter?.emit(["type": "notify.cancelledAll"])
    }

    func handleForeground(_ notification: UNNotification) {
        let info = notification.request.content.userInfo
        let id = (info["id"] as? String) ?? notification.request.identifier
        let title = notification.request.content.title
        let body = notification.request.content.body
        emitter?.emit(["type": "notify.fired", "id": id, "title": title, "body": body, "foreground": true])
    }

    func handleResponse(_ response: UNNotificationResponse) {
        let info = response.notification.request.content.userInfo
        let id = (info["id"] as? String) ?? response.notification.request.identifier
        let title = response.notification.request.content.title
        let body = response.notification.request.content.body
        emitter?.emit(["type": "notify.tapped", "id": id, "title": title, "body": body])
    }

    private func string(_ value: Any?, fallback: String) -> String {
        if let s = value as? String, !s.isEmpty { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return fallback
    }

    private func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let d = value as? Double { return d }
        if let s = value as? String { return Double(s) }
        return nil
    }
}
