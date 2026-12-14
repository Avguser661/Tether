import SwiftUI

/// Glass banner at the top of the main window when a newer scrcpy is out.
struct UpdateBanner: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var updates: UpdateService

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: updates.status == .upgrading ? "arrow.triangle.2.circlepath" : "arrow.down.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                if updates.status == .upgrading {
                    Text("Updating scrcpy…").font(.system(size: 13, weight: .semibold))
                    Text("Homebrew is installing the new version.").font(.caption).foregroundStyle(.secondary)
                } else if let latest = updates.latestVersion {
                    Text("scrcpy \(latest) is available").font(.system(size: 13, weight: .semibold))
                    Text("You have \(state.scrcpyVersion ?? "an older version").")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if updates.status == .upgrading {
                ProgressView().controlSize(.small)
            } else {
                Menu {
                    Link("Release Notes", destination: UpdateService.releasesURL)
                    Button("Remind Me Later") { updates.dismissBanner() }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                if updates.isBrewManaged {
                    Button("Update") { Task { await updates.upgrade() } }
                        .primaryButtonStyle()
                        .controlSize(.small)
                        .help(state.isMirroring ? "Mirroring will stop while scrcpy updates" : "Runs brew upgrade scrcpy")
                } else {
                    Link("Download", destination: UpdateService.releasesURL)
                        .controlSize(.small)
                }
            }
        }
        .padding(12)
        .glassPanel(cornerRadius: 18, tint: Color.blue.opacity(0.18))
    }
}
