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
}
