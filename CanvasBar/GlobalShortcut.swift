import AppKit
import Carbon.HIToolbox

/// Opens CanvasBar from any app with ⌃⌥C.
///
/// Uses Carbon's hot key API because it's the only one that works system-wide
/// without asking for Accessibility permission.
enum GlobalShortcut {
    static let displayName = "⌃⌥C"
    static let defaultsKey = "globalShortcutEnabled"

    private static var hotKey: EventHotKeyRef?
    private static var handler: EventHandlerRef?

    /// Turns the shortcut on or off. Returns false if macOS refused it.
    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        if !enabled {
            if let hotKey { UnregisterEventHotKey(hotKey) }
            hotKey = nil
            return true
        }
        guard hotKey == nil else { return true }

        if handler == nil {
            var event = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                // Carbon delivers hot keys on the main thread.
                MainActor.assumeIsolated { GlobalShortcut.togglePopover() }
                return noErr
            }, 1, &event, nil, &handler)
        }
        let id = EventHotKeyID(signature: 0x4342_4152 /* "CBAR" */, id: 1)
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
        return status == noErr
    }

    /// SwiftUI has no way to open a MenuBarExtra from code, so click its
    /// menu bar button instead.
    private static func togglePopover() {
        for window in NSApp.windows {
            if let view = window.contentView, let button = statusBarButton(in: view) {
                button.performClick(nil)
                return
            }
        }
    }

    private static func statusBarButton(in view: NSView) -> NSStatusBarButton? {
        if let button = view as? NSStatusBarButton { return button }
        for subview in view.subviews {
            if let button = statusBarButton(in: subview) { return button }
        }
        return nil
    }
}
