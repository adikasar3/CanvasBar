import Foundation

nonisolated struct Note: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var createdAt = Date()
    /// When the note was checked off. Checked notes are removed a short time later.
    var completedAt: Date?

    var isDone: Bool { completedAt != nil }
}
