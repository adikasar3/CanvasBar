import ServiceManagement
import SwiftUI

/// The Settings window, split into toolbar tabs like Apple's own apps.
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
            AssignmentSettings()
                .tabItem { Label("Assignments", systemImage: "checklist") }
            MenuBarSettings()
                .tabItem { Label("Menu Bar", systemImage: "menubar.rectangle") }
        }
        .frame(width: 480)
        .background(WindowObserver(
            onAttach: { window in
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
            },
            onClose: { SettingsWindow.didClose() }
        ))
    }
}

private extension View {
    /// The grouped look of System Settings, sized to fit its content.
    func settingsPane() -> some View {
        formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Small gray text under a section or a row's title.
private struct Caption: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @Environment(CanvasStore.self) private var store
    @AppStorage(GlobalShortcut.defaultsKey) private var shortcutEnabled = false
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: setLaunchAtLogin
                ))
                if loginStatus == .requiresApproval {
                    LabeledContent("Allow CanvasBar in System Settings") {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
                Toggle(isOn: Binding(
                    get: { shortcutEnabled },
                    set: { shortcutEnabled = GlobalShortcut.setEnabled($0) && $0 }
                )) {
                    Text("Keyboard shortcut")
                    Text("Press \(GlobalShortcut.displayName) to open CanvasBar from any app.")
                }
            }

            Section {
                LabeledContent {
                    Button("Show in Finder") { store.revealDataFile() }
                } label: {
                    Text("Saved data")
                    Text("Your notes, check marks, and streak.")
                }
            }

            Section("About") {
                LabeledContent("Version", value: Self.version)
            }

            Section {
                LabeledContent {
                    Button("Quit") { NSApp.terminate(nil) }
                } label: {
                    Text("Quit CanvasBar")
                    Text("Removes it from the menu bar until you open it again.")
                }
            }
        }
        .settingsPane()
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    /// "2.1 (4)", read from the app itself so it's never out of date.
    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }()

    private func setLaunchAtLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginError = "Couldn’t change this: \(error.localizedDescription)"
        }
        loginStatus = SMAppService.mainApp.status
    }
}

// MARK: - Assignments

private struct AssignmentSettings: View {
    @Environment(CanvasStore.self) private var store
    @State private var draftURL = ""
    @State private var remindersBlocked = false

    private var draftIsSaved: Bool {
        draftURL.trimmingCharacters(in: .whitespacesAndNewlines) == store.canvasURL
    }

    var body: some View {
        @Bindable var store = store

        Form {
            Section {
                TextField("Feed link", text: $draftURL, prompt: Text("Paste link from Canvas"))
                    .onSubmit(connect)
                HStack {
                    connectionStatus
                    Spacer()
                    Button("Connect", action: connect)
                        .disabled(draftURL.trimmingCharacters(in: .whitespaces).isEmpty
                                  || (draftIsSaved && store.isLoading))
                }
            } header: {
                Text("Canvas Calendar")
            } footer: {
                Caption("In Canvas, open **Calendar** and click **Calendar Feed** at the bottom of the right sidebar, then copy the link. Keep it private: anyone with the link can see your calendar.")
            }

            Section("Show") {
                Toggle(isOn: $store.showsOverdue) {
                    Text("Overdue assignments")
                    Text("Unchecked work stays for two days after it was due.")
                }
                Toggle(isOn: $store.includeCalendarEvents) {
                    Text("Calendar events")
                    Text("Lectures, office hours, and other events.")
                }
            }

            Section("Reminders") {
                Picker(selection: $store.reminderHours) {
                    Text("Never").tag(0)
                    Divider()
                    ForEach(Reminders.hourChoices, id: \.self) { hours in
                        Text(hours == 1 ? "1 hour before" : "\(hours) hours before").tag(hours)
                    }
                } label: {
                    Text("Remind me")
                    Text("For assignments you haven’t checked off.")
                }
                if remindersBlocked && store.reminderHours != 0 {
                    LabeledContent("Notifications are off for CanvasBar") {
                        Button("Open Notifications…", action: openNotificationSettings)
                    }
                }
            }
        }
        .settingsPane()
        .onAppear { draftURL = store.canvasURL }
        .task(id: store.reminderHours) {
            if store.reminderHours != 0 { _ = await Reminders.requestPermission() }
            remindersBlocked = await Reminders.isBlocked()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { remindersBlocked = await Reminders.isBlocked() }
        }
    }

    @ViewBuilder
    private var connectionStatus: some View {
        if !store.hasFeedURL || !draftIsSaved {
            Text(store.hasFeedURL ? "Press Connect to use the new link." : "Not connected")
                .foregroundStyle(.secondary)
        } else if store.isLoading {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Connecting…").foregroundStyle(.secondary)
            }
        } else if let error = store.errorMessage {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        } else if let count = store.feedItemCount {
            Label("Connected. Found \(count) calendar items.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if store.lastUpdated != nil {
            Label("Connected", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }

    private func connect() {
        store.setCanvasURL(draftURL)
        draftURL = store.canvasURL
    }

    private func openNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Menu Bar

private struct MenuBarSettings: View {
    @AppStorage("monochromeMenuBarIcon") private var monochromeIcon = false
    @AppStorage("showMenuBarCount") private var showCount = true
    @AppStorage("menuBarLogo") private var logo: SchoolLogo = .washington

    var body: some View {
        Form {
            Section("Icon") {
                SchoolLogoPicker(selection: $logo, monochrome: monochromeIcon)
                Toggle("Monochrome", isOn: $monochromeIcon)
            }
            Section {
                Toggle(isOn: $showCount) {
                    Text("Assignment count")
                    Text("Shows how many are left today.")
                }
            }
        }
        .settingsPane()
    }
}

#Preview {
    SettingsView().environment(CanvasStore.preview())
}
