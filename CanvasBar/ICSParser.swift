import Foundation

/// A small iCalendar (.ics) reader for Canvas calendar feeds.
nonisolated enum ICSParser {
    /// Parses the feed off the main thread. Canvas feeds can hold a whole
    /// term's worth of events.
    @concurrent
    static func parseInBackground(_ text: String) async -> [Assignment] {
        parse(text)
    }

    static func parse(_ text: String) -> [Assignment] {
        var results: [Assignment] = []
        var seenIDs: Set<String> = []
        var event: [String: Property]?
        // Sub-components like VALARM have their own SUMMARY etc.; ignore them.
        var nestedDepth = 0

        for line in unfold(text) {
            if line.hasPrefix("BEGIN:") {
                if line == "BEGIN:VEVENT" && event == nil {
                    event = [:]
                } else if event != nil {
                    nestedDepth += 1
                }
                continue
            }
            if line.hasPrefix("END:") {
                if nestedDepth > 0 {
                    nestedDepth -= 1
                } else if line == "END:VEVENT", let props = event {
                    // Lists need unique IDs, so skip repeats.
                    if let item = makeAssignment(from: props), seenIDs.insert(item.id).inserted {
                        results.append(item)
                    }
                    event = nil
                }
                continue
            }
            guard event != nil, nestedDepth == 0, let prop = Property(line: line) else { continue }
            // Keep the first occurrence of each property.
            if event?[prop.name] == nil { event?[prop.name] = prop }
        }
        return results
    }

    // MARK: - Building assignments

    private static func makeAssignment(from props: [String: Property]) -> Assignment? {
        guard let summary = props["SUMMARY"].map({ unescape($0.value) }), !summary.isEmpty,
              let start = props["DTSTART"],
              let (date, isAllDay) = parseDate(start)
        else { return nil }

        let (title, course) = splitTitleAndCourse(summary)
        let uid = props["UID"]?.value ?? "\(summary)|\(start.value)"
        let url = props["URL"].flatMap { URL(string: unescape($0.value)) }

        return Assignment(
            id: uid,
            title: title,
            course: course,
            dueDate: date,
            isAllDay: isAllDay,
            url: url,
            // Canvas UIDs look like "event-assignment-123" or "event-calendar-event-456".
            isCalendarEvent: uid.hasPrefix("event-") && !uid.hasPrefix("event-assignment")
        )
    }

    /// Canvas puts the course in brackets at the end: "Homework 3 [CSE 121 A Au 26]".
    private static func splitTitleAndCourse(_ summary: String) -> (String, String) {
        guard summary.hasSuffix("]"), let open = summary.lastIndex(of: "[") else {
            return (summary, "Canvas")
        }
        let title = summary[..<open].trimmingCharacters(in: .whitespaces)
        let course = summary[summary.index(after: open)..<summary.index(before: summary.endIndex)]
            .trimmingCharacters(in: .whitespaces)
        if title.isEmpty || course.isEmpty { return (summary, "Canvas") }
        return (title, course)
    }

    // MARK: - Lines and properties

    struct Property {
        let name: String
        let params: [String: String]
        let value: String

        /// Parses `NAME;PARAM=VALUE;PARAM2="quoted:value":THE VALUE`.
        init?(line: String) {
            var inQuotes = false
            var colon: String.Index?
            for i in line.indices {
                let ch = line[i]
                if ch == "\"" { inQuotes.toggle() }
                else if ch == ":" && !inQuotes { colon = i; break }
            }
            guard let colon else { return nil }

            let head = line[..<colon].split(separator: ";", omittingEmptySubsequences: false)
            guard let rawName = head.first, !rawName.isEmpty else { return nil }
            name = rawName.uppercased()
            var params: [String: String] = [:]
            for part in head.dropFirst() {
                let pair = part.split(separator: "=", maxSplits: 1)
                guard pair.count == 2 else { continue }
                params[pair[0].uppercased()] = pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
            self.params = params
            value = String(line[line.index(after: colon)...])
        }
    }

    /// Joins folded lines (continuations start with a space or tab).
    private static func unfold(_ text: String) -> [String] {
        var lines: [String] = []
        lines.reserveCapacity(text.count / 40)
        text.enumerateLines { line, _ in
            if let first = line.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += line.dropFirst()
            } else {
                lines.append(line)
            }
        }
        return lines
    }

    /// Undoes iCalendar text escaping in a single pass, so "\\n" stays a
    /// literal backslash plus "n" instead of being misread as a newline.
    private static func unescape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        var iterator = text.makeIterator()
        while let ch = iterator.next() {
            guard ch == "\\" else { out.append(ch); continue }
            switch iterator.next() {
            case "n", "N": out.append(" ")
            case let next?: out.append(next)
            case nil: out.append("\\")
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Dates

    /// Handles `20261209T235900Z` (UTC), `20261209T235900` with or without a
    /// TZID, and all-day `20261209`. Parsed by hand: faster than DateFormatter
    /// and independent of the user's locale settings.
    private static func parseDate(_ prop: Property) -> (Date, Bool)? {
        let value = prop.value.trimmingCharacters(in: .whitespaces)
        let digits = Array(value.utf8)

        func number(_ range: Range<Int>) -> Int? {
            var n = 0
            for i in range {
                guard i < digits.count, (48...57).contains(digits[i]) else { return nil }
                n = n * 10 + Int(digits[i] - 48)
            }
            return n
        }

        guard let year = number(0..<4), let month = number(4..<6), let day = number(6..<8) else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        var components = DateComponents(year: year, month: month, day: day)
        let isAllDay = digits.count == 8 || prop.params["VALUE"] == "DATE"

        if isAllDay {
            calendar.timeZone = .current
        } else {
            guard digits.count >= 15, digits[8] == UInt8(ascii: "T"),
                  let hour = number(9..<11), let minute = number(11..<13), let second = number(13..<15)
            else { return nil }
            components.hour = hour
            components.minute = minute
            components.second = second
            if digits.last == UInt8(ascii: "Z") {
                calendar.timeZone = TimeZone(identifier: "UTC")!
            } else if let tzid = prop.params["TZID"], let zone = TimeZone(identifier: tzid) {
                calendar.timeZone = zone
            } else {
                calendar.timeZone = .current
            }
        }

        guard let date = calendar.date(from: components) else { return nil }
        return (date, isAllDay)
    }
}
