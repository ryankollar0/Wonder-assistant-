import EventKit
import Foundation

enum EventKitService {
    static let store = EKEventStore()

    static func reminderAccess() -> Bool {
        if #available(iOS 17.0, *) {
            return EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        }
        return EKEventStore.authorizationStatus(for: .reminder) == .authorized
    }

    static func calendarAccess() -> Bool {
        if #available(iOS 17.0, *) {
            return EKEventStore.authorizationStatus(for: .event) == .fullAccess
        }
        return EKEventStore.authorizationStatus(for: .event) == .authorized
    }

    static func requestReminders(_ done: @escaping (Bool) -> Void) {
        let finish: (Bool, Error?) -> Void = { ok, _ in DispatchQueue.main.async { done(ok) } }
        if #available(iOS 17.0, *) {
            store.requestFullAccessToReminders(completion: finish)
        } else {
            store.requestAccess(to: .reminder, completion: finish)
        }
    }

    static func requestCalendar(_ done: @escaping (Bool) -> Void) {
        let finish: (Bool, Error?) -> Void = { ok, _ in DispatchQueue.main.async { done(ok) } }
        if #available(iOS 17.0, *) {
            store.requestFullAccessToEvents(completion: finish)
        } else {
            store.requestAccess(to: .event, completion: finish)
        }
    }

    @discardableResult
    static func addReminder(title: String, date: Date?) -> Bool {
        guard reminderAccess() else { return false }
        let r = EKReminder(eventStore: store)
        r.title = title
        r.calendar = store.defaultCalendarForNewReminders()
        if let date = date {
            r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        }
        do { try store.save(r, commit: true); return true } catch { return false }
    }

    @discardableResult
    static func addEvent(title: String, start: Date, end: Date) -> Bool {
        guard calendarAccess() else { return false }
        let ev = EKEvent(eventStore: store)
        ev.title = title
        ev.startDate = start
        ev.endDate = end
        ev.calendar = store.defaultCalendarForNewEvents
        do { try store.save(ev, span: .thisEvent, commit: true); return true } catch { return false }
    }
}
