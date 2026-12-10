import SwiftUI

@main
struct CanvasBarApp: App {
    @State private var store: CanvasStore
    @AppStorage("monochromeMenuBarIcon") private var monochromeIcon = false
    @AppStorage("menuBarLogo") private var logo: SchoolLogo = .washington

    init() {
        let store = CanvasStore()
        store.start()
        _store = State(initialValue: store)
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environment(store)
        } label: {
            Image(nsImage: logo.menuBarImage(monochrome: monochromeIcon))
                .accessibilityLabel("CanvasBar")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(store)
        }
    }
}
