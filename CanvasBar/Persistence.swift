import Foundation
import OSLog

/// Everything CanvasBar keeps between launches.
nonisolated struct SavedData: Codable, Sendable {
    var notes: [Note] = []
    var completedAssignmentIDs: Set<String> = []
    /// The last successful download, so the list shows up instantly on launch
    /// and still works offline.
    var cachedAssignments: [Assignment] = []
    var lastUpdated: Date?
    var streak: Streak?

    init() {}

    // Every field is optional when reading, so adding a field later never
    // makes an older file unreadable (which would lose the user's notes).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        notes = try c.decodeIfPresent([Note].self, forKey: .notes) ?? []
        completedAssignmentIDs = try c.decodeIfPresent(Set<String>.self, forKey: .completedAssignmentIDs) ?? []
        cachedAssignments = try c.decodeIfPresent([Assignment].self, forKey: .cachedAssignments) ?? []
        lastUpdated = try c.decodeIfPresent(Date.self, forKey: .lastUpdated)
        // A damaged streak shouldn't take the notes down with it.
        streak = try? c.decodeIfPresent(Streak.self, forKey: .streak)
    }
}

/// Reads and writes `SavedData` as a human-readable JSON file in
/// ~/Library/Containers/com.adikasar.CanvasBar/Data/Library/Application Support/CanvasBar/
nonisolated struct Persistence: Sendable {
    let fileURL: URL

    static let standard: Persistence = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Persistence(fileURL: base.appendingPathComponent("CanvasBar/CanvasBar.json"))
    }()

    private static let log = Logger(subsystem: "com.adikasar.CanvasBar", category: "Persistence")

    func load() -> SavedData {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return SavedData() }
        do {
            let data = try Data(contentsOf: fileURL)
            return try Self.decoder.decode(SavedData.self, from: data)
        } catch {
            // Never silently overwrite a file we couldn't read: move it aside
            // so the notes in it can still be recovered by hand.
            Self.log.error("Could not read saved data: \(error.localizedDescription, privacy: .public)")
            let stamp = Int(Date().timeIntervalSince1970)
            let backup = fileURL.deletingPathExtension().appendingPathExtension("unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            return SavedData()
        }
    }

    func save(_ saved: SavedData) {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try Self.encoder.encode(saved)
            // .atomic writes to a temp file and swaps it in, so a crash or
            // power loss mid-write can't leave a half-written file behind.
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.log.error("Could not save data: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
