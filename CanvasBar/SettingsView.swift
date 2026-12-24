import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(CanvasStore.self) private var store
    @AppStorage("monochromeMenuBarIcon") private var monochromeIcon = false
    @AppStorage("showMenuBarCount") private var showCount = true
    @AppStorage("menuBarLogo") private var logo: SchoolLogo = .washington

    @AppStorage(GlobalShortcut.defaultsKey) private var shortcutEnabled = false

    @State private var draftURL = ""
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?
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
                Toggle("Include calendar events", isOn: $store.includeCalendarEvents)
                Toggle("Show overdue assignments", isOn: $store.showsOverdue)
            } header: {
                Text("Canvas Calendar")
            } footer: {
                Text("In Canvas, open **Calendar** and click **Calendar Feed** at the bottom of the right sidebar, then copy the link. Keep it private: anyone with the link can see your calendar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Menu Bar Icon") {
                SchoolLogoPicker(selection: $logo, monochrome: monochromeIcon)
                Toggle("Monochrome", isOn: $monochromeIcon)
                Toggle("Show number of assignments left today", isOn: $showCount)
            }

            Section {
                Picker("Remind me", selection: $store.reminderHours) {
                    Text("Never").tag(0)
                    Divider()
                    ForEach(Reminders.hourChoices, id: \.self) { hours in
                        Text(hours == 1 ? "1 hour before" : "\(hours) hours before").tag(hours)
                    }
                }
                if remindersBlocked && store.reminderHours != 0 {
                    LabeledContent("Notifications are off for CanvasBar") {
                        Button("Open Notifications…", action: openNotificationSettings)
                    }
                    .font(.callout)
                }
            } header: {
                Text("Reminders")
            } footer: {
                Text("One notification before each assignment you haven’t checked off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .task(id: store.reminderHours) {
                if store.reminderHours != 0 { _ = await Reminders.requestPermission() }
                remindersBlocked = await Reminders.isBlocked()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { remindersBlocked = await Reminders.isBlocked() }
            }

            Section("General") {
                Toggle("Open at login", isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: setLaunchAtLogin
                ))
                Toggle("Open from any app with \(GlobalShortcut.displayName)", isOn: Binding(
                    get: { shortcutEnabled },
                    set: { shortcutEnabled = GlobalShortcut.setEnabled($0) && $0 }
                ))
                if loginStatus == .requiresApproval {
                    LabeledContent("Allow CanvasBar in System Settings") {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    .font(.callout)
                }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
            }

            Section("Data") {
                LabeledContent("Notes and check marks") {
                    Button("Show in Finder") { store.revealDataFile() }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            draftURL = store.canvasURL
            loginStatus = SMAppService.mainApp.status
        }
        .background(WindowObserver(
            onAttach: { window in
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
            },
            onClose: { SettingsWindow.didClose() }
        ))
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

#Preview {
    SettingsView().environment(CanvasStore.preview())
}
