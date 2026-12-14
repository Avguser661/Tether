import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true
    @ViewState private var adbVersion: String?
    @ViewState private var scrcpyVersion: String?

    var body: some View {
        Form {
            Section {
                BinaryPathRow(name: "adb", detected: state.adbURL, version: adbVersion, customPath: $state.customADBPath)
                BinaryPathRow(name: "scrcpy", detected: state.scrcpyURL, version: scrcpyVersion, customPath: $state.customScrcpyPath)
                HStack {
                    Text("Searched: /opt/homebrew/bin, /usr/local/bin and your shell's $PATH.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        Task { await state.detectBinaries(); await loadVersions() }
                    } label: {
                        if state.isDetecting { ProgressView().controlSize(.small) } else { Text("Re-detect") }
                    }
                    .disabled(state.isDetecting)
                }
            } header: {
                Text("Tools")
            }

            Section {
                Toggle("Show in menu bar", isOn: $showMenuBarExtra)
                Text("When on, DroidMirror keeps running in the menu bar after its window closes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("General")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .task { await loadVersions() }
    }

    private func loadVersions() async {
        adbVersion = nil
        scrcpyVersion = nil
        if let adb = state.adbURL,
           let result = try? await ProcessRunner.run(adb, ["version"], timeout: 5) {
            adbVersion = result.out.split(whereSeparator: \.isNewline).first.map(String.init)
        }
        if let scrcpy = state.scrcpyURL,
           let result = try? await ProcessRunner.run(scrcpy, ["--version"], environment: ToolEnvironment.make(adb: state.adbURL, scrcpy: scrcpy), timeout: 5) {
            scrcpyVersion = result.combined.split(whereSeparator: \.isNewline).first.map(String.init)
        }
    }
}

private struct BinaryPathRow: View {
    let name: String
    let detected: URL?
    let version: String?
    @Binding var customPath: String
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: detected != nil ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(detected != nil ? .green : .red)
                Text(name).font(.system(.body, design: .monospaced).weight(.semibold))
                Spacer()
                if let version {
                    Text(version).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Text(detected?.path ?? "Not found")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            HStack {
                TextField("Custom path (optional)", text: $customPath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.caption, design: .monospaced))
                    .onSubmit { Task { await state.detectBinaries() } }
                Button("Choose…", action: choose)
                if !customPath.isEmpty {
                    Button("Clear") {
                        customPath = ""
                        Task { await state.detectBinaries() }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.title = "Choose the \(name) binary"
        panel.prompt = "Use \(name)"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.treatsFilePackagesAsDirectories = true
        panel.directoryURL = URL(fileURLWithPath: detected?.deletingLastPathComponent().path ?? "/opt/homebrew/bin")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customPath = url.path
        Task { await state.detectBinaries() }
    }
}
