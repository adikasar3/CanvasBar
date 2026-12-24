import AppKit
import SwiftUI

/// A consistent color per course, like calendar colors in Apple's Calendar app.
enum CourseColor {
    private static let palette: [Color] = [.blue, .purple, .pink, .orange, .teal, .green, .indigo, .red, .mint, .cyan, .brown]

    static func color(for course: String) -> Color {
        // A fixed hash (djb2). Swift's hashValue changes every launch, which
        // would reshuffle the colors each time the app starts.
        var hash: UInt64 = 5381
        for byte in course.utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        return palette[Int(hash % UInt64(palette.count))]
    }
}

/// The round Reminders-style check button.
struct CheckButton: View {
    let isOn: Bool
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(isOn ? AnyShapeStyle(tint) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 20, height: 20)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Completed" : "Not completed")
        .accessibilityAddTraits(.isToggle)
    }
}

/// A full-width row that acts like a menu item: a title, with a shortcut or
/// status on the right.
struct MenuRow: View {
    let title: String
    let detail: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    init(_ title: String, detail: String, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .foregroundStyle(isEnabled ? .primary : .secondary)
                Spacer()
                Text(detail)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.primary.opacity(isHovering && isEnabled ? 0.1 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(title)
    }
}

/// The rounded hover highlight shared by all rows.
struct RowBackground: ViewModifier {
    let isHighlighted: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.primary.opacity(isHighlighted ? 0.06 : 0))
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

extension View {
    func rowBackground(highlighted: Bool) -> some View {
        modifier(RowBackground(isHighlighted: highlighted))
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    var titleColor: Color = .secondary
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(titleColor)
            Spacer()
            trailing
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title: title) { EmptyView() }
    }
}

/// Opening Settings from a menu bar–only app: the app has no Dock icon, so
/// macOS won't bring its windows forward on their own. Temporarily become a
/// regular app while Settings is open, then go back.
enum SettingsWindow {
    static func open(using openSettings: OpenSettingsAction) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        openSettings()
    }

    static func didClose() {
        NSApp.setActivationPolicy(.accessory)
    }
}

/// Grabs the hosting NSWindow, to bring the Settings window to the front and
/// notice when it closes.
struct WindowObserver: NSViewRepresentable {
    var onAttach: (NSWindow) -> Void
    var onClose: @MainActor () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            onAttach(window)
            context.coordinator.observe(window, onClose: onClose)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var token: NSObjectProtocol?

        func observe(_ window: NSWindow, onClose: @escaping @MainActor () -> Void) {
            token = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { _ in
                MainActor.assumeIsolated { onClose() }
            }
        }

        deinit {
            if let token { NotificationCenter.default.removeObserver(token) }
        }
    }
}
