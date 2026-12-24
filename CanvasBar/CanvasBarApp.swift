import SwiftUI

@main
struct CanvasBarApp: App {
    @State private var store: CanvasStore

    init() {
        let store = CanvasStore()
        store.start()
        GlobalShortcut.setEnabled(UserDefaults.standard.bool(forKey: GlobalShortcut.defaultsKey))
        _store = State(initialValue: store)
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environment(store)
        } label: {
            MenuBarLabel()
                .environment(store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(store)
        }
    }
}

/// The school logo, plus how many assignments are left today.
private struct MenuBarLabel: View {
    @Environment(CanvasStore.self) private var store
    @AppStorage("monochromeMenuBarIcon") private var monochromeIcon = false
    @AppStorage("menuBarLogo") private var logo: SchoolLogo = .washington
    @AppStorage("showMenuBarCount") private var showCount = true

    var body: some View {
        let count = showCount ? store.remainingTodayCount : 0

        HStack {
            Image(nsImage: logo.menuBarImage(monochrome: monochromeIcon))
            if count > 0 {
                Text("\(count)")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 0 ? "CanvasBar, \(count) left today" : "CanvasBar")
    }
}
