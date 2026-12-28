import EventKit
import SwiftUI

final class CalendarService: ObservableObject {
    static let shared = CalendarService()
    @Published private(set) var events: [EKEvent] = []
    @Published private(set) var reminders: [EKReminder] = []
    @Published private(set) var eventAccess = EKEventStore.authorizationStatus(for: .event)
    @Published private(set) var reminderAccess = EKEventStore.authorizationStatus(for: .reminder)
    @Published var day = Calendar.current.startOfDay(for: Date()) { didSet { reload() } }
    private let store = EKEventStore()

    private init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) {
            [weak self] _ in self?.reload()
        }
    }

    func requestEvents() {
        store.requestFullAccessToEvents { _, _ in DispatchQueue.main.async { self.reload() } }
    }
    func requestReminders() {
        store.requestFullAccessToReminders { _, _ in DispatchQueue.main.async { self.reload() } }
    }

    func reload() {
        eventAccess = EKEventStore.authorizationStatus(for: .event)
        reminderAccess = EKEventStore.authorizationStatus(for: .reminder)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        if eventAccess == .fullAccess {
            let isToday = Calendar.current.isDateInToday(day)
            events = store.events(
                matching: store.predicateForEvents(withStart: day, end: end, calendars: nil)
            )
            .filter { !isToday || $0.isAllDay || $0.endDate > Date() }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
        }
        if reminderAccess == .fullAccess {
            store.fetchReminders(
                matching: store.predicateForIncompleteReminders(
                    withDueDateStarting: nil, ending: nil, calendars: nil)
            ) { found in
                let sorted = (found ?? []).sorted {
                    ($0.dueDateComponents?.date ?? .distantFuture)
                        < ($1.dueDateComponents?.date ?? .distantFuture)
                }
                DispatchQueue.main.async { self.reminders = Array(sorted.prefix(20)) }
            }
        }
    }

    func complete(_ r: EKReminder) {
        r.isCompleted = true
        do {
            try store.save(r, commit: true)
            reminders.removeAll { $0.calendarItemIdentifier == r.calendarItemIdentifier }
        } catch { r.isCompleted = false }
    }
}
