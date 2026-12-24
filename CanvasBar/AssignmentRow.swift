import SwiftUI

struct AssignmentRow: View {
    let assignment: Assignment
    let isDone: Bool
    let now: Date
    /// Adds the day to the due time, for rows that aren't due today.
    var showsDay = false
    let onToggle: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var isHovering = false

    private var courseColor: Color { CourseColor.color(for: assignment.course) }

    private var isPastDue: Bool {
        !isDone && !assignment.isAllDay && assignment.dueDate < now
    }

    private var dueText: String {
        if !isDone, let timeLeft = assignment.timeLeft(at: now) { return timeLeft }
        return exactDueText
    }

    private var exactDueText: String {
        let time = assignment.dueDate.formatted(date: .omitted, time: .shortened)
        guard showsDay else { return assignment.isAllDay ? "All day" : time }
        let day = assignment.shortDay(relativeTo: now)
        return assignment.isAllDay ? day : "\(day) \(time)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CheckButton(isOn: isDone, tint: courseColor, action: onToggle)

            VStack(alignment: .leading, spacing: 3) {
                Text(assignment.title)
                    .lineLimit(2)
                    .strikethrough(isDone, color: .secondary)
                    .foregroundStyle(isDone ? .secondary : .primary)

                HStack(spacing: 5) {
                    Circle()
                        .fill(courseColor)
                        .frame(width: 6, height: 6)
                    Text(assignment.course)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 3) {
                Text(dueText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isPastDue ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .help(exactDueText)
                if assignment.url != nil {
                    Image(systemName: "arrow.up.forward")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .opacity(isHovering ? 1 : 0)
                }
            }
            .padding(.top, 1)
        }
        .rowBackground(highlighted: isHovering)
        .onHover { isHovering = $0 }
        .onTapGesture(perform: open)
        .help(assignment.url != nil ? "Open in Canvas" : "")
        .contextMenu {
            Button(isDone ? "Mark as Not Done" : "Mark as Done", action: onToggle)
            if assignment.url != nil {
                Button("Open in Canvas", action: open)
            }
            Divider()
            Button("Copy Title") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(assignment.title, forType: .string)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: isDone ? "Mark as not done" : "Mark as done", onToggle)
    }

    private func open() {
        if let url = assignment.url { openURL(url) }
    }
}

#Preview {
    let store = CanvasStore.preview()
    VStack(spacing: 0) {
        ForEach(store.dueToday) { item in
            AssignmentRow(assignment: item, isDone: store.isCompleted(item), now: Date()) {}
        }
    }
    .padding()
    .frame(width: 340)
}
