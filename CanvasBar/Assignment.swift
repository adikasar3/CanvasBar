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
