import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var state: AppState
    @ViewState private var copied = false

    private let installCommand = "brew install scrcpy android-platform-tools"

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tint)
                .padding(.top, 28)

            VStack(spacing: 6) {
                Text("Set up DroidMirror")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("DroidMirror uses two free command-line tools to talk to your Android phone. Install them with Homebrew, then check again.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Card {
                binaryRow(name: "adb", detail: "Android Platform Tools", url: state.adbURL)
                Divider()
                binaryRow(name: "scrcpy", detail: "Screen mirroring engine", url: state.scrcpyURL)
            }

            Card {
                SectionHeader(title: "Install with Homebrew")
                HStack(spacing: 8) {
                    Text(installCommand)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.25)))
                    Button {
                        Clipboard.copy(installCommand)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "Copied" : "Copy Command", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
                Text("No Homebrew? Get it from brew.sh first. Then turn on USB debugging on your phone: Settings → About phone → tap Build number 7 times → Developer options → USB debugging.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                OpenSettingsButton(title: "Choose Paths Manually…")
                Spacer()
                Button {
                    Task { await state.detectBinaries() }
                } label: {
                    if state.isDetecting {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Re-check", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(state.isDetecting)
            }
            .padding(.bottom, 20)
        }
        .padding(.horizontal, 22)
        .frame(width: 420)
    }

    private func binaryRow(name: String, detail: String, url: URL?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: url != nil ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(url != nil ? .green : .red)
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(.body, design: .monospaced).weight(.semibold))
                Text(url?.path ?? "\(detail) — not found")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}
