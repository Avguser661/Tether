import SwiftUI

/// Toolbar shown while mirroring: screenshot, recording, Android nav keys.
struct QuickActionsBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        Card(padding: 12) {
            SectionHeader(title: "Quick Actions")
            HStack(spacing: 8) {
                ActionButton(title: "Screenshot", symbol: "camera") { state.takeScreenshot() }
                ActionButton(
                    title: state.isRecording ? "Stop Rec" : "Record",
                    symbol: state.isRecording ? "stop.circle.fill" : "record.circle",
                    tint: state.isRecording ? .red : nil
                ) { state.toggleRecording() }
                .disabled(state.isTransitioning)
                .help("Recording restarts the mirror session and saves to ~/Movies")
            }
            HStack(spacing: 6) {
                ForEach(AndroidKey.allCases) { key in
                    ActionButton(title: key.label, symbol: key.symbol, compact: true) { state.send(key) }
                }
            }
        }
    }
}

private struct ActionButton: View {
    let title: String
    let symbol: String
    var tint: Color? = nil
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: compact ? 14 : 17))
                    .foregroundStyle(tint ?? .primary)
                if !compact {
                    Text(title).font(.system(size: 11, weight: .medium))
                }
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 30 : 44)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
    }
}
