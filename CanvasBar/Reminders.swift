import AppKit
import UserNotifications

/// How long before a deadline to send a reminder.
enum ReminderLead: Int, CaseIterable, Identifiable {
    case off = 0
    case oneHour = 1
    case threeHours = 3

    var id: Int { rawValue }
    var interval: TimeInterval { TimeInterval(rawValue) * 60 * 60 }

    var name: String {
        switch self {
        case .off: "Off"
        case .oneHour: "1 hour before"
        case .threeHours: "3 hours before"
        }
    }
}

/// Keeps the reminders macOS has scheduled in line with the assignment list.
/// macOS delivers them itself, so they arrive even if CanvasBar has quit.
final class Reminders: NSObject, UNUserNotificationCenterDelegate {
    /// macOS only holds on to a limited number of pending notifications.
    private static let limit = 60
    private nonisolated static let urlKey = "url"

    private var center: UNUserNotificationCenter { .current() }
    private var syncTask: Task<Void, Never>?

    /// Must run at launch, so clicking a reminder works when it opens the app.
    func start() {
        center.delegate = self
    }

    /// Asks for permission the first time. Returns whether reminders can be shown.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func isBlocked() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Replaces the scheduled reminders with ones for `assignments`.
    func sync(_ assignments: [Assignment], lead: ReminderLead) {
        let wanted = lead == .off ? [] : assignments
            .filter { $0.deadline.addingTimeInterval(-lead.interval) > Date() }
            .prefix(Self.limit)
            .map { Self.request(for: $0, lead: lead) }
        let wantedIDs = Set(wanted.map(\.identifier))

        syncTask?.cancel()
        syncTask = Task {
            let pending = await center.pendingNotificationRequests().map(\.identifier)
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: pending.filter { !wantedIDs.contains($0) })
            for request in wanted {
                guard !Task.isCancelled else { return }
                // Adding a request with the same ID replaces the old one, so
                // a changed due date moves its reminder.
                try? await center.add(request)
            }
        }
    }

    private static func request(for assignment: Assignment, lead: ReminderLead) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = assignment.title
        let due = assignment.isAllDay
            ? "Due by the end of the day"
            : "Due at \(assignment.dueDate.formatted(date: .omitted, time: .shortened))"
        content.body = "\(assignment.course) · \(due)"
        content.sound = .default
        if let url = assignment.url { content.userInfo = [urlKey: url.absoluteString] }

        let fireDate = assignment.deadline.addingTimeInterval(-lead.interval)
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: fireDate)
        return UNNotificationRequest(
            identifier: assignment.id,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Show reminders even while the popover or Settings is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Clicking a reminder opens the assignment in Canvas.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let link = response.notification.request.content.userInfo[Self.urlKey] as? String,
              let url = URL(string: link)
        else { return }
        await MainActor.run { _ = NSWorkspace.shared.open(url) }
    }
}
