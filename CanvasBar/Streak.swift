import Foundation

/// Counts the days in a row without a missed assignment.
///
/// A day counts once it's over and everything due that day is checked off
/// (days with nothing due count too). An assignment left unchecked past its due
/// day resets the count. Checking it off while it can still be overdue brings
/// the streak back, since it may only have been forgotten.
///
/// Only two dates are saved. The count is worked out from them, so it stays
/// right even if the app isn't running at midnight.
nonisolated struct Streak: Codable, Equatable, Sendable {
    /// The first day of the current run.
    private(set) var startDay: Day
    /// Days before this one are final and won't be looked at again.
    private(set) var settledBefore: Day

    init(today: Day) {
        startDay = today
        settledBefore = today
    }

    func count(today: Day, assignments: [Assignment], completedIDs: Set<String>) -> Int {
        max(0, runStart(before: today, assignments, completedIDs).days(until: today))
    }

    /// Makes the result final for every day before `day`. Must run before the
    /// check marks for those days are thrown away.
    mutating func settle(before day: Day, assignments: [Assignment], completedIDs: Set<String>) {
        guard day > settledBefore else { return }
        startDay = runStart(before: day, assignments, completedIDs)
        settledBefore = day
    }

    /// The day after the latest miss, or the saved start if there isn't one.
    private func runStart(before end: Day, _ assignments: [Assignment], _ completedIDs: Set<String>) -> Day {
        let lastMiss = assignments
            .filter { !$0.isCalendarEvent && !completedIDs.contains($0.id) }
            .map { Day($0.dueDate) }
            .filter { $0 >= settledBefore && $0 < end }
            .max()
        guard let lastMiss else { return startDay }
        return max(startDay, lastMiss.next)
    }
}

/// A calendar day with no time or time zone, saved as "2026-12-24". Traveling
/// can't shift it the way it would a `Date`.
nonisolated struct Day: Hashable, Comparable, Codable, Sendable {
    private let year: Int
    private let month: Int
    private let day: Int

    init(_ date: Date, calendar: Calendar = .current) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        (year, month, day) = (parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    var next: Day {
        Day(utcDate.addingTimeInterval(24 * 60 * 60), calendar: Self.utc)
    }

    func days(until other: Day) -> Int {
        Int((other.utcDate.timeIntervalSince(utcDate) / (24 * 60 * 60)).rounded())
    }

    static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    // UTC has no daylight saving, so every day is exactly 24 hours.
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private var utcDate: Date {
        Self.utc.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    // MARK: Codable

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let parts = try container.decode(String.self).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected yyyy-MM-dd")
        }
        (year, month, day) = (parts[0], parts[1], parts[2])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(format: "%04d-%02d-%02d", year, month, day))
    }
}
