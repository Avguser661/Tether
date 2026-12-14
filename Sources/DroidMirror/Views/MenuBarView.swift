import AppKit
import SwiftUI

/// Contents of the menu bar extra (menu style).
struct MenuBarView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("DroidMirror — \(state.isRecording ? "Recording" : state.status.label)")

        if state.binariesReady {
            Divider()
            if state.devices.isEmpty {
                Text("No devices connected")
            } else {
                Picker("Device", selection: Binding(
                    get: { state.selectedSerial ?? "" },
                    set: { state.selectedSerial = $0 }
                )) {
                    ForEach(state.devices) { device in
                        Text("\(state.displayName(for: device)) (\(device.connectionType.label))")
                            .tag(device.serial)
                    }
                }
                .disabled(state.isMirroring)
            }

            Button(state.isMirroring ? "Stop Mirroring" : "Start Mirroring") { state.toggleMirroring() }
                .disabled(!state.isMirroring && state.selectedDevice?.isReady != true)

            if state.isMirroring {
                Button("Take Screenshot") { state.takeScreenshot() }
                Button(state.isRecording ? "Stop Recording" : "Start Recording") { state.toggleRecording() }
                Menu("Send Key") {
                    ForEach(AndroidKey.allCases) { key in
                        Button(key.label) { state.send(key) }
                    }
                }
            }
        }

        Divider()
        Button("Mirror Window Shortcuts") {
            openWindow(id: "shortcuts")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Open DroidMirror") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        OpenSettingsButton(title: "Settings…")
        Divider()
        Button("Quit DroidMirror") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
