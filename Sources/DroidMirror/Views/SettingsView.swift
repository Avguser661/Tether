import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var updates: UpdateService
    @AppStorage("showMenuBarExtra") private var showMenuBarExtra = true
    @AppStorage("autoCheckUpdates") private var autoCheckUpdates = true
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
                Button("Show Setup Guide…") { state.showSetupTour = true }
            } header: {
                Text("General")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(updateSummary)
                        if let checked = updates.lastChecked {
                            Text("Last checked \(checked.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if updates.status == .checking || updates.status == .upgrading {
                        ProgressView().controlSize(.small)
                    } else if updates.latestVersion != nil, updates.isBrewManaged {
                        Button("Update Now") { Task { await updates.upgrade() } }
                    } else {
                        Button("Check Now") { Task { await updates.check(manual: true) } }
                    }
                }
                Toggle("Check for scrcpy updates automatically (once a day)", isOn: $autoCheckUpdates)
                if !updates.isBrewManaged {
                    Text("scrcpy wasn't installed with Homebrew, so updates are downloaded from GitHub instead.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Updates")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .task { await loadVersions() }
    }

    private var updateSummary: String {
        let installed = state.scrcpyVersion.map { "scrcpy \($0)" } ?? "scrcpy"
        switch updates.status {
        case .idle: return installed
        case .checking: return "Checking for updates…"
        case .upToDate: return "\(installed) is up to date"
        case .available(let latest): return "scrcpy \(latest) is available (you have \(state.scrcpyVersion ?? "?"))"
        case .upgrading: return "Updating with Homebrew…"
        case .failed(let message): return message
        }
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
