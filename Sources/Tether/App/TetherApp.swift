import AppKit
import SwiftUI

@main
struct TetherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var state = AppState.shared
    @StateObject private var updates = UpdateService.shared
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true

    init() {
        // Runs before AppState or any @AppStorage reads settings.
        LegacySettings.migrate()
    }

    var body: some Scene {
        Window("Tether", id: "main") {
            ContentView()
                .environmentObject(state)
                .environmentObject(updates)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            AppCommands(state: state, updates: updates)
            CommandMenu("Mirror") {
                Button(state.isMirroring ? "Stop Mirroring" : "Start Mirroring") { state.toggleMirroring() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!state.isMirroring && state.selectedDevice?.isReady != true)
                Divider()
                Button("Take Screenshot") { state.takeScreenshot() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(!state.isMirroring)
                Button(state.isRecording ? "Stop Recording" : "Start Recording") { state.toggleRecording() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(!state.isMirroring)
                Divider()
                ForEach(AndroidKey.allCases) { key in
                    Button(key.label) { state.send(key) }
                }
                .disabled(!state.isMirroring)
                Divider()
                Button("Rename Device…") {
                    if let device = state.selectedDevice { state.requestRename(device) }
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(state.selectedDevice == nil)
                Button("Refresh Devices") { Task { await state.refreshDevices() } }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(state)
                .environmentObject(updates)
        }

        Window("Mirror Window Shortcuts", id: "shortcuts") {
            ShortcutsView()
        }
        .windowResizability(.contentMinSize)

        MenuBarExtra(isInserted: $showMenuBarExtra) {
            MenuBarView()
                .environmentObject(state)
        } label: {
            Image(systemName: state.status == .active ? "iphone.radiowaves.left.and.right" : "iphone")
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["showMenuBarExtra": true])
        // Needed when launched as a bare executable (`swift run`).
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        NotificationService.configure()
        installSignalHandlers()
        Task {
            await AppState.shared.detectBinaries()
            if !UserDefaults.standard.bool(forKey: "hasCompletedSetupTour") {
                AppState.shared.showSetupTour = true
            }
            if UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true {
                await UpdateService.shared.checkIfDue()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppState.shared.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the menu bar if the extra is enabled.
        !UserDefaults.standard.bool(forKey: "showMenuBarExtra")
    }

    /// SIGTERM/SIGINT (e.g. `kill`, Ctrl-C under `swift run`) bypass
    /// applicationWillTerminate; route them through a normal quit so scrcpy is stopped.
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signalSources.append(source)
        }
    }
}

/// App-menu and Help-menu items (they need `openWindow`, which lives in the environment).
struct AppCommands: Commands {
    @ObservedObject var state: AppState
    @ObservedObject var updates: UpdateService
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Task { await updates.check(manual: true) } }
                .disabled(updates.status == .checking || updates.status == .upgrading)
        }
        CommandGroup(replacing: .help) {
            Button("Mirror Window Shortcuts") { openWindow(id: "shortcuts") }
                .keyboardShortcut("/", modifiers: .command)
            Button("Setup Guide…") {
                openWindow(id: "main")
                state.showSetupTour = true
            }
            Divider()
            Link("scrcpy Documentation", destination: URL(string: "https://github.com/Genymobile/scrcpy#readme")!)
        }
    }
}
