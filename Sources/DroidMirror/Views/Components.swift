import AppKit
import SwiftUI

/// Rounded, softly-filled container used for every section.
struct Card<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
    }
}

struct SectionHeader<Accessory: View>: View {
    let title: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Spacer()
            accessory
        }
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(title: String) {
        self.title = title
        self.accessory = EmptyView()
    }
}

/// Coloured dot + label; pulses while connecting.
struct StatusPill: View {
    let status: MirrorStatus
    var recording = false
    @ViewState private var pulse = false

    private var color: Color {
        switch status {
        case .disconnected: return .gray
        case .connecting: return .orange
        case .active: return .green
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(recording ? .red : color)
                .frame(width: 8, height: 8)
                .opacity(status == .connecting && pulse ? 0.3 : 1)
                .animation(status == .connecting ? .easeInOut(duration: 0.7).repeatForever() : .default, value: pulse)
            Text(recording ? "Recording" : status.label)
                .font(.system(size: 11.5, weight: .medium))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill((recording ? Color.red : color).opacity(0.14)))
        .onAppear { pulse = true }
    }
}

/// Behind-window translucency for the main window.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

/// Opens the Settings window on macOS 13 and 14+.
struct OpenSettingsButton: View {
    var title = "Open Settings…"

    var body: some View {
        if #available(macOS 14.0, *) {
            SettingsLink { Text(title) }
        } else {
            Button(title) {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}

enum Clipboard {
    static func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }
}

/// Alias for SwiftUI's `State` property wrapper.
/// Recent macOS SDKs also declare a `@State` *macro* whose implementation ships
/// only with full Xcode; Command Line Tools builds fail on it. Referring to the
/// property-wrapper struct through a typealias behaves identically and builds
/// with both toolchains.
typealias ViewState = SwiftUI.State
