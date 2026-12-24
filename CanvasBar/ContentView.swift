import SwiftUI

struct ContentView: View {
    enum Field: Hashable {
        case newNote
        case note(UUID)
    }

    @Environment(CanvasStore.self) private var store
    @Environment(\.openSettings) private var openSettings
    @FocusState private var focus: Field?
    @State private var newNoteText = ""
    @AppStorage("comingUpExpanded") private var comingUpExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message = store.errorMessage {
                        errorBanner(message)
                    }
                    if store.hasFeedURL {
                        overdueSection
                        assignmentsSection
                        comingUpSection
                    } else {
                        connectCard
                    }
                    notesSection
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Grow with the content, then scroll past this height.
            .frame(maxHeight: 480)
            .fixedSize(horizontal: false, vertical: true)

            Divider()

            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .frame(width: 340)
        .defaultFocus($focus, .newNote)
        .onAppear { store.popoverDidOpen() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Today")
                    .font(.title3.weight(.semibold))
                Text(store.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if store.hasFeedURL {
                streakBadge(store.streakDays)
                    .padding(.trailing, 4)
            }
            if store.hasFeedURL {
                if store.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 26, height: 26)
                } else {
                    IconButton(systemImage: "arrow.clockwise", label: "Refresh (⌘R)") {
                        store.refresh()
                    }
                    .keyboardShortcut("r")
                }
            }
            IconButton(systemImage: "gearshape", label: "Settings (⌘,)") {
                SettingsWindow.open(using: openSettings)
            }
            .keyboardShortcut(",")
        }
    }

    private func streakBadge(_ days: Int) -> some View {
        let description = days == 1
            ? "1 day without a missed assignment"
            : "\(days) days without a missed assignment"

        return HStack(spacing: 3) {
            Image(systemName: "flame.fill")
                .foregroundStyle(.orange)
            Text(days == 1 ? "1 day" : "\(days) days")
                .monospacedDigit()
        }
        .font(.caption.weight(.semibold))
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.orange.opacity(0.15), in: Capsule())
        .help(description)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }

    // MARK: - Assignments

    private var assignmentsSection: some View {
        let items = store.dueToday
        let remaining = items.filter { !store.isCompleted($0) }.count

        return VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Due Today") {
                if items.isEmpty {
                    EmptyView()
                } else if remaining == 0 {
                    Label("All done", systemImage: "checkmark")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.green)
                } else {
                    Text("\(remaining) left")
                }
            }

            if items.isEmpty {
                emptyRow
            } else {
                ForEach(items) { row(for: $0) }
            }
        }
    }

    /// Unchecked work from the last couple of days. Hidden when there isn't any.
    @ViewBuilder
    private var overdueSection: some View {
        let items = store.overdue
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: "Overdue", titleColor: .red) { EmptyView() }
                ForEach(items) { row(for: $0, showsDay: true) }
            }
        }
    }

    private func row(for item: Assignment, showsDay: Bool = false) -> some View {
        AssignmentRow(
            assignment: item,
            isDone: store.isCompleted(item),
            now: store.now,
            showsDay: showsDay
        ) {
            withAnimation(.snappy) { store.toggleAssignment(item) }
        }
    }

    /// The next seven days, folded into one line until clicked.
    @ViewBuilder
    private var comingUpSection: some View {
        let items = store.comingUp
        if !items.isEmpty {
            let remaining = items.filter { !store.isCompleted($0) }.count

            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.snappy) { comingUpExpanded.toggle() }
                } label: {
                    SectionHeader(title: "Coming Up") {
                        HStack(spacing: 5) {
                            Text(remaining == 0 ? "All done" : "\(remaining) in the next 7 days")
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .rotationEffect(.degrees(comingUpExpanded ? 90 : 0))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(comingUpExpanded ? "Expanded" : "Collapsed")

                if comingUpExpanded {
                    ForEach(items) { row(for: $0, showsDay: true) }
                }
            }
        }
    }

    private var emptyRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if store.isLoading && store.lastUpdated == nil {
                ProgressView().controlSize(.small).frame(width: 20)
                Text("Loading your calendar…")
            } else {
                Image(systemName: "sparkles")
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nothing due today")
                    if let next = store.nextUp {
                        Text("Next: \(next.title), \(next.shortDay(relativeTo: store.now))")
                            .font(.caption)
                            .lineLimit(2)
                    }
                }
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private var connectCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tint)
            Text("Connect Your Canvas Calendar")
                .font(.headline)
            Text("Paste your Canvas calendar feed link in Settings to see what’s due each day.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings…") {
                SettingsWindow.open(using: openSettings)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry") { store.refresh() }
                .controlSize(.small)
        }
        .padding(10)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("Notes")

            ForEach(store.notes) { note in
                NoteRow(
                    note: note,
                    text: noteTextBinding(note.id),
                    focus: $focus,
                    onToggle: { withAnimation(.snappy) { store.toggleNote(id: note.id) } },
                    onFinishEditing: { store.finishEditingNote(id: note.id) },
                    onDelete: { store.deleteNote(id: note.id) }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            newNoteRow
        }
    }

    private var newNoteRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(.tint)
                .frame(width: 20, height: 20)
            TextField("Add a note", text: $newNoteText)
                .textFieldStyle(.plain)
                .focused($focus, equals: .newNote)
                .onSubmit(addNote)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { focus = .newNote }
    }

    private func addNote() {
        withAnimation(.snappy) { store.addNote(newNoteText) }
        newNoteText = ""
        focus = .newNote  // stay ready for the next one
    }

    /// Bound by ID rather than array index, so deleting a note while another
    /// is being edited can't crash with an out-of-range index.
    private func noteTextBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { store.notes.first { $0.id == id }?.text ?? "" },
            set: { store.updateNoteText(id: id, to: $0) }
        )
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Text(updatedText)
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer()
        }
        .background {
            // Quit lives in Settings; this only keeps ⌘Q working here.
            Button("Quit CanvasBar") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var updatedText: String {
        guard store.hasFeedURL else { return "Not connected" }
        guard let date = store.lastUpdated else { return store.isLoading ? "Updating…" : "Not updated yet" }
        let isToday = Calendar.current.isDateInToday(date)
        return "Updated " + date.formatted(date: isToday ? .omitted : .abbreviated, time: .shortened)
    }
}

#Preview("Assignments") {
    ContentView().environment(CanvasStore.preview())
}

#Preview("Not connected") {
    ContentView().environment(CanvasStore.preview(empty: true, connected: false))
}
