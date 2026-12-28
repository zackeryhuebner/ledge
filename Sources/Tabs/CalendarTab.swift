import EventKit
import SwiftUI

struct CalendarTab: View {
    let accent: Color
    @ObservedObject private var cal = CalendarService.shared
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 2) { ForEach(0..<7, id: \.self) { dayButton($0) } }
                if cal.eventAccess == .fullAccess {
                    if cal.events.isEmpty {
                        EmptyState(icon: "calendar", title: "Nothing scheduled")
                    } else {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 4) {
                                ForEach(Array(cal.events.enumerated()), id: \.offset) { eventRow($0.element) }
                            }
                        }
                    }
                } else {
                    access("Show your events", denied: cal.eventAccess == .denied, pane: "Calendars") {
                        cal.requestEvents()
                    }
                }
            }.frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                Text("Reminders").font(.system(size: 12, weight: .bold))
                if cal.reminderAccess == .fullAccess {
                    if cal.reminders.isEmpty {
                        EmptyState(icon: "checkmark.circle", title: "All done")
                    } else {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 5) {
                                ForEach(cal.reminders, id: \.calendarItemIdentifier) { reminderRow($0) }
                            }
                        }
                    }
                } else {
                    access("Show your reminders", denied: cal.reminderAccess == .denied, pane: "Reminders") {
                        cal.requestReminders()
                    }
                }
            }.frame(maxWidth: .infinity)
        }
        .onAppear { cal.day = Calendar.current.startOfDay(for: Date()) }
    }

    private func access(_ title: String, denied: Bool, pane: String, _ ask: @escaping () -> Void) -> some View
    {
        EmptyState(
            icon: "lock.fill", title: title, detail: denied ? "Turned off in System Settings." : "",
            button: denied ? "Open Settings" : "Allow access"
        ) {
            if denied {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")!)
            } else {
                ask()
            }
        }
    }
    private func dayButton(_ offset: Int) -> some View {
        let c = Calendar.current, d = c.date(byAdding: .day, value: offset, to: c.startOfDay(for: Date()))!,
            on = c.isDate(d, inSameDayAs: cal.day)
        return Button {
            cal.day = d
        } label: {
            VStack(spacing: 1) {
                Text(d.formatted(.dateTime.weekday(.narrow))).font(.system(size: 9)).opacity(0.6)
                Text(d.formatted(.dateTime.day())).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? accent : .clear)).contentShape(
                Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(d.formatted(date: .complete, time: .omitted))
    }
    private func eventRow(_ e: EKEvent) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(Color(cgColor: e.calendar?.cgColor ?? CGColor(gray: 1, alpha: 1))).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.title ?? "Event").font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(
                    e.isAllDay
                        ? "All day"
                        : "\(e.startDate.formatted(date: .omitted, time: .shortened)) – \(e.endDate.formatted(date: .omitted, time: .shortened))"
                ).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }.frame(height: 32).padding(.horizontal, 6).card(8)
    }
    private func reminderRow(_ r: EKReminder) -> some View {
        HStack(spacing: 7) {
            Button {
                cal.complete(r)
            } label: {
                Image(systemName: "circle").font(.system(size: 13))
            }.buttonStyle(.plain).help("Mark done")
            Text(r.title ?? "Reminder").font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 4)
            if let due = r.dueDateComponents.flatMap({ Calendar.current.date(from: $0) }) {
                Text(due.formatted(.dateTime.month(.abbreviated).day())).font(.system(size: 10))
                    .foregroundStyle(
                        due < Calendar.current.startOfDay(for: Date()) ? .red : .white.opacity(0.5))
            }
        }
    }
}
