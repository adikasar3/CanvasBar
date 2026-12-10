import SwiftUI

struct NoteRow: View {
    let note: Note
    @Binding var text: String
    var focus: FocusState<ContentView.Field?>.Binding
    let onToggle: () -> Void
    let onFinishEditing: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    private var isEditing: Bool { focus.wrappedValue == .note(note.id) }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CheckButton(isOn: note.isDone, action: onToggle)
                .help(note.isDone ? "Clears in a few seconds. Click to keep it." : "Mark as done")

            Group {
                if note.isDone {
                    Text(note.text)
                        .strikethrough(color: .secondary)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    // Notes are edited in place, like Reminders.
                    TextField("Note", text: $text, axis: .vertical)
                        .textFieldStyle(.plain)
                        .focused(focus, equals: .note(note.id))
                        .onSubmit { focus.wrappedValue = nil }
                }
            }
            .padding(.top, 1)

            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isEditing ? 1 : 0)
            .help("Delete")
            .accessibilityLabel("Delete note")
            .padding(.top, 2)
        }
        .rowBackground(highlighted: isHovering && !isEditing)
        .onHover { isHovering = $0 }
        .onChange(of: isEditing) { wasEditing, editing in
            if wasEditing && !editing { onFinishEditing() }
        }
        .contextMenu {
            Button(note.isDone ? "Mark as Not Done" : "Mark as Done", action: onToggle)
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}
