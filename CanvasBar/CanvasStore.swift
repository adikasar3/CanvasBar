import AppKit
import Observation
import SwiftUI

@Observable
final class CanvasStore {
    /// How long a checked-off note stays visible before it's removed.
    static let checkedNoteLifetime: Duration = .seconds(30)
    private static let refreshInterval: TimeInterval = 15 * 60
    private static let retryInterval: TimeInterval = 5 * 60
    private static let cacheDays = 8
    /// How many days unfinished work stays in the list after its due day.
    private static let overdueDays = 2

    // MARK: Saved state (written to disk)

    private(set) var notes: [Note] = []
    private(set) var completedAssignmentIDs: Set<String> = []
    /// Everything from the last couple of days through the next week, sorted
    /// by due date.
    private(set) var assignments: [Assignment] = []
    private(set) var lastUpdated: Date?
    /// Starts with the first successful download.
    private var streak: Streak?

    // MARK: Settings (UserDefaults)

    private(set) var canvasURL: String
    var includeCalendarEvents: Bool {
        didSet { defaults.set(includeCalendarEvents, forKey: Keys.includeEvents) }
    }

    var showsOverdue: Bool {
        didSet { defaults.set(showsOverdue, forKey: Keys.showsOverdue) }
    }
    /// Hours before a deadline to send a reminder; 0 means never.
    var reminderHours: Int {
        didSet {
            defaults.set(reminderHours, forKey: Keys.reminderHours)
            syncReminders()
        }
    }

    // MARK: Live state

    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var feedItemCount: Int?
    /// Updated every minute, so "past due" and the current day stay correct
    /// even if the popover is never reopened.
    private(set) var now = Date()

    var hasFeedURL: Bool { !canvasURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var dataFileURL: URL? { persistence?.fileURL }

    /// Assignments from the last couple of days that were never checked off.
    /// One that was just checked stays until the popover is next opened, so a
    /// misclick can be undone.
    var overdue: [Assignment] {
        guard showsOverdue else { return [] }
        let startOfToday = Calendar.current.startOfDay(for: now)
        return assignments.filter {
            $0.dueDate < startOfToday && $0.dueDate >= overdueStart && !$0.isCalendarEvent
                && (!isCompleted($0) || justCheckedIDs.contains($0.id))
        }
    }

    var dueToday: [Assignment] {
        let calendar = Calendar.current
        return assignments.filter {
            calendar.isDate($0.dueDate, inSameDayAs: now)
                && (includeCalendarEvents || !$0.isCalendarEvent)
        }
    }

    /// The number shown in the menu bar. Lectures and other calendar events
    /// aren't something to finish, so they never count.
    var remainingTodayCount: Int {
        dueToday.filter { !$0.isCalendarEvent && !isCompleted($0) }.count
    }

    /// Due after today, through the end of the saved week.
    var comingUp: [Assignment] {
        guard let tomorrow = Calendar.current.date(
            byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) else { return [] }
        return assignments.filter {
            $0.dueDate >= tomorrow && (includeCalendarEvents || !$0.isCalendarEvent)
        }
    }

    /// Days in a row without a missed assignment.
    var streakDays: Int {
        streak?.count(today: Day(now), assignments: assignments, completedIDs: completedAssignmentIDs) ?? 0
    }

    /// The next unfinished assignment after today, if there is one this week.
    var nextUp: Assignment? {
        comingUp.first { !$0.isCalendarEvent && !isCompleted($0) }
    }

    func isCompleted(_ assignment: Assignment) -> Bool {
        completedAssignmentIDs.contains(assignment.id)
    }

    // MARK: Private

    private var justCheckedIDs: Set<String> = []

    private var overdueStart: Date {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -Self.overdueDays, to: startOfToday) ?? startOfToday
    }

    private enum Keys {
        static let canvasURL = "canvasURL"  // same key the first version used
        static let includeEvents = "includeCalendarEvents"
        static let showsOverdue = "showOverdueAssignments"
        static let reminderHours = "reminderLeadHours"
    }

    @ObservationIgnored private let persistence: Persistence?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastAttempt: Date?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshToken = UUID()
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var noteRemovalTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// Set by `start()`, so previews never schedule real notifications.
    @ObservationIgnored private var reminders: Reminders?
    @ObservationIgnored private var tickTask: Task<Void, Never>?

    /// - Parameter persistence: where to save; `nil` keeps everything in memory (previews).
    init(persistence: Persistence? = .standard, defaults: UserDefaults = .standard) {
        self.persistence = persistence
        self.defaults = defaults
        canvasURL = defaults.string(forKey: Keys.canvasURL) ?? ""
        includeCalendarEvents = defaults.bool(forKey: Keys.includeEvents)
        showsOverdue = defaults.object(forKey: Keys.showsOverdue) as? Bool ?? true
        let savedHours = defaults.integer(forKey: Keys.reminderHours)
        reminderHours = Reminders.hourChoices.contains(savedHours) ? savedHours : 0

        if let saved = persistence?.load() {
            notes = saved.notes
            completedAssignmentIDs = saved.completedAssignmentIDs
            assignments = saved.cachedAssignments.sorted { $0.dueDate < $1.dueDate }
            lastUpdated = saved.lastUpdated
            streak = saved.streak
        }
        resumeNoteRemovals()
    }

    /// Starts background work: the minute timer, wake and quit handling, and
    /// the first refresh. Called once at launch (not for previews).
    func start() {
        guard tickTask == nil else { return }

        reminders = Reminders()
        reminders?.start()
        syncReminders()

        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self?.tick()
            }
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        })
        observers.append(center.addObserver(
            forName: .NSCalendarDayChanged, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.now = Date() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Wi-Fi takes a moment to reconnect after waking; the next tick
            // (within a minute) will refresh.
            MainActor.assumeIsolated { self?.lastAttempt = nil }
        })

        refresh()
    }

    // MARK: - Refreshing

    /// Called whenever the popover opens.
    func popoverDidOpen() {
        now = Date()
        justCheckedIDs = []
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 120 { return }
        refresh()
    }

    private func tick() {
        now = Date()
        guard hasFeedURL, !isLoading else { return }
        let interval = errorMessage == nil ? Self.refreshInterval : Self.retryInterval
        if lastAttempt == nil || Date().timeIntervalSince(lastAttempt!) >= interval {
            refresh()
        }
    }

    /// Starts a refresh, cancelling one already running.
    func refresh() {
        refreshTask?.cancel()
        guard hasFeedURL else {
            isLoading = false
            errorMessage = nil
            return
        }
        guard let url = CalendarFetcher.normalizedURL(from: canvasURL) else {
            isLoading = false
            errorMessage = CalendarFetcher.FetchError.invalidURL.errorDescription
            return
        }

        let token = UUID()
        refreshToken = token
        isLoading = true
        lastAttempt = Date()

        refreshTask = Task { [weak self] in
            do {
                let text = try await CalendarFetcher.fetch(url)
                let items = await ICSParser.parseInBackground(text)
                self?.apply(items, token: token)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.refreshToken == token else { return }
                self.errorMessage = error.localizedDescription
                self.isLoading = false
            }
        }
    }

    private func apply(_ items: [Assignment], token: UUID) {
        // Ignore results from an older request (e.g. the URL changed meanwhile).
        guard refreshToken == token else { return }

        now = Date()
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let windowEnd = calendar.date(byAdding: .day, value: Self.cacheDays, to: startOfToday) ?? now

        // Settle the streak first: it needs the full feed, and the check marks
        // that are about to be forgotten.
        if streak == nil { streak = Streak(today: Day(now)) }
        streak?.settle(before: Day(overdueStart), assignments: items, completedIDs: completedAssignmentIDs)

        assignments = items
            .filter { $0.dueDate >= overdueStart && $0.dueDate < windowEnd }
            .sorted { $0.dueDate < $1.dueDate }
        // Forget check marks only for things that are over. Items missing from
        // the feed keep theirs, since Canvas sometimes leaves things out briefly.
        completedAssignmentIDs.subtract(items.filter { $0.dueDate < overdueStart }.map(\.id))

        feedItemCount = items.count
        lastUpdated = now
        errorMessage = nil
        isLoading = false
        scheduleSave()
        syncReminders()
    }

    /// Saves a new feed link and reloads. Clears the old list if the link changed.
    func setCanvasURL(_ newValue: String) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != canvasURL {
            canvasURL = trimmed
            defaults.set(trimmed, forKey: Keys.canvasURL)
            // The check marks are cleared below, so finished days must be final.
            now = Date()
            streak?.settle(before: Day(now), assignments: assignments, completedIDs: completedAssignmentIDs)
            assignments = []
            completedAssignmentIDs = []
            lastUpdated = nil
            feedItemCount = nil
            scheduleSave()
            syncReminders()
        }
        refresh()
    }

    // MARK: - Assignments

    func toggleAssignment(_ assignment: Assignment) {
        if completedAssignmentIDs.contains(assignment.id) {
            completedAssignmentIDs.remove(assignment.id)
        } else {
            completedAssignmentIDs.insert(assignment.id)
            justCheckedIDs.insert(assignment.id)
        }
        scheduleSave()
        syncReminders()
    }

    private func syncReminders() {
        reminders?.sync(assignments.filter { !$0.isCalendarEvent && !isCompleted($0) }, hoursBefore: reminderHours)
    }

    // MARK: - Notes

    func addNote(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        notes.append(Note(text: trimmed))
        scheduleSave()
    }

    func updateNoteText(id: UUID, to text: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), notes[i].text != text else { return }
        notes[i].text = text
        scheduleSave()
    }

    /// Called when editing ends. A note edited down to nothing is deleted.
    func finishEditingNote(id: UUID) {
        guard let note = notes.first(where: { $0.id == id }) else { return }
        let trimmed = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteNote(id: id)
        } else if trimmed != note.text {
            updateNoteText(id: id, to: trimmed)
        }
    }

    func toggleNote(id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        if notes[i].isDone {
            notes[i].completedAt = nil
            noteRemovalTasks.removeValue(forKey: id)?.cancel()
        } else {
            notes[i].completedAt = Date()
            scheduleRemoval(of: id, after: Self.checkedNoteLifetime)
        }
        scheduleSave()
    }

    func deleteNote(id: UUID) {
        noteRemovalTasks.removeValue(forKey: id)?.cancel()
        withAnimation(.smooth) {
            notes.removeAll { $0.id == id }
        }
        scheduleSave()
    }

    private func scheduleRemoval(of id: UUID, after delay: Duration) {
        noteRemovalTasks[id]?.cancel()
        noteRemovalTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.noteRemovalTasks[id] = nil
            self.deleteNote(id: id)
        }
    }

    /// After a relaunch, finish removing notes that were checked before quitting.
    private func resumeNoteRemovals() {
        let lifetime = TimeInterval(Self.checkedNoteLifetime.components.seconds)
        let expired = notes.filter { note in
            guard let done = note.completedAt else { return false }
            return Date().timeIntervalSince(done) >= lifetime
        }.map(\.id)
        if !expired.isEmpty {
            notes.removeAll { expired.contains($0.id) }
            scheduleSave()
        }
        for note in notes {
            guard let done = note.completedAt else { continue }
            let remaining = lifetime - Date().timeIntervalSince(done)
            scheduleRemoval(of: note.id, after: .seconds(max(remaining, 0)))
        }
    }

    // MARK: - Saving

    /// Batches rapid changes (like typing) into a single write.
    private func scheduleSave() {
        guard persistence != nil else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        var saved = SavedData()
        saved.notes = notes
        saved.completedAssignmentIDs = completedAssignmentIDs
        saved.cachedAssignments = assignments
        saved.lastUpdated = lastUpdated
        saved.streak = streak
        persistence?.save(saved)
    }

    func revealDataFile() {
        guard let url = persistence?.fileURL else { return }
        saveNow()
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

// MARK: - Preview data

extension CanvasStore {
    static func preview(empty: Bool = false, connected: Bool = true) -> CanvasStore {
        let defaults = UserDefaults(suiteName: "CanvasBarPreview-\(UUID().uuidString)")!
        if connected { defaults.set("https://canvas.uw.edu/feeds/calendars/user_example.ics", forKey: Keys.canvasURL) }
        let store = CanvasStore(persistence: nil, defaults: defaults)
        guard !empty else { return store }

        let today = Calendar.current.startOfDay(for: Date())
        func at(_ hour: Int, _ minute: Int) -> Date {
            Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: today)!
        }
        store.assignments = [
            Assignment(id: "event-assignment-0", title: "Discussion Post 5", course: "ENGL 131 C Au 26",
                       dueDate: Calendar.current.date(byAdding: .day, value: -1, to: at(23, 59))!,
                       isAllDay: false, url: URL(string: "https://canvas.uw.edu"), isCalendarEvent: false),
            Assignment(id: "event-assignment-1", title: "Reading Quiz 7", course: "INFO 200 A Au 26",
                       dueDate: at(10, 0), isAllDay: false, url: URL(string: "https://canvas.uw.edu"), isCalendarEvent: false),
            Assignment(id: "event-assignment-2", title: "Problem Set 6: Dynamic Programming", course: "CSE 373 B Au 26",
                       dueDate: at(17, 0), isAllDay: false, url: URL(string: "https://canvas.uw.edu"), isCalendarEvent: false),
            Assignment(id: "event-assignment-3", title: "Lab Report 4", course: "PHYS 121 AC Au 26",
                       dueDate: at(23, 59), isAllDay: false, url: nil, isCalendarEvent: false),
            Assignment(id: "event-assignment-4", title: "Project Proposal", course: "INFO 200 A Au 26",
                       dueDate: Calendar.current.date(byAdding: .day, value: 1, to: at(9, 0))!,
                       isAllDay: false, url: URL(string: "https://canvas.uw.edu"), isCalendarEvent: false),
            Assignment(id: "event-assignment-5", title: "Problem Set 7: Graphs", course: "CSE 373 B Au 26",
                       dueDate: Calendar.current.date(byAdding: .day, value: 3, to: today)!,
                       isAllDay: true, url: URL(string: "https://canvas.uw.edu"), isCalendarEvent: false),
        ]
        store.completedAssignmentIDs = ["event-assignment-1"]
        store.notes = [
            Note(text: "Bring calculator to the midterm"),
            Note(text: "Email TA about regrade", completedAt: Date()),
            Note(text: "Office hours Thursday 3:30 in CSE2 152"),
        ]
        store.lastUpdated = Date()
        return store
    }
}
