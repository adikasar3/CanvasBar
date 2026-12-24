import Foundation

/// One item from the Canvas calendar feed.
nonisolated struct Assignment: Identifiable, Codable, Hashable, Sendable {
    /// The feed's UID (e.g. `event-assignment-123456`). Stable across refreshes,
    /// so check marks survive reloading the feed.
    let id: String
    let title: String
    let course: String
    let dueDate: Date
    let isAllDay: Bool
    /// Link back to the item in Canvas, when the feed provides one.
    let url: URL?
    /// True for regular calendar events (lectures, office hours), false for
    /// things that are actually due.
    let isCalendarEvent: Bool

    /// The moment it's due. All-day items are due at the end of their day.
    var deadline: Date {
        guard isAllDay else { return dueDate }
        return Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: dueDate) ?? dueDate
    }

    /// "in 45m" or "in 2h 10m" once the deadline is within three hours.
    func timeLeft(at now: Date) -> String? {
        let seconds = dueDate.timeIntervalSince(now)
        guard !isAllDay, seconds > 0, seconds <= 3 * 60 * 60 else { return nil }
        // Round up, so it never reads "in 0m" before the deadline.
        let minutes = Int((seconds / 60).rounded(.up))
        let (h, m) = (minutes / 60, minutes % 60)
        if h == 0 { return "in \(m)m" }
        return m == 0 ? "in \(h)h" : "in \(h)h \(m)m"
    }

    /// The due day in short form: "Fri", or "Dec 31" once a weekday alone
    /// would be ambiguous (a full week or more away).
    func shortDay(relativeTo now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: dueDate)).day ?? 0
        return abs(days) < 7
            ? dueDate.formatted(.dateTime.weekday(.abbreviated))
            : dueDate.formatted(.dateTime.month(.abbreviated).day())
    }
}
