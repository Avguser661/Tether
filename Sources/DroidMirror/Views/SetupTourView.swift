import AppKit
import SwiftUI

/// Three-step setup guide shown on first launch (and from Help → Setup Guide…).
/// Covers the three things people get stuck on: USB debugging, Wireless
/// debugging, and macOS's Local Network permission.
struct SetupTourView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hasCompletedSetupTour") private var hasCompletedTour = false
    @ViewState private var page = 0

    private struct Page {
        let symbol: String
        let tint: Color
        let title: String
        let intro: String
        let steps: [String]
        let note: String?
    }

    private let pages: [Page] = [
        Page(symbol: "cable.connector",
             tint: .green,
             title: "Turn on USB debugging",
             intro: "This lets your Mac control the phone. You only do it once.",
             steps: [
                "On the phone, open Settings → About phone → Software information.",
                "Tap Build number 7 times until it says Developer mode is on. (On non-Samsung phones Build number is directly under About phone.)",
                "Go back to Settings → Developer options and turn on USB debugging.",
                "Plug the phone into your Mac and tap Allow on the “Allow USB debugging?” prompt. Tick “Always allow from this computer”.",
             ],
             note: "Your phone appears in DroidMirror's device list as soon as you tap Allow."),
        Page(symbol: "wifi",
             tint: .teal,
             title: "Go wireless",
             intro: "Android 11 and newer can mirror over Wi-Fi with no cable at all.",
             steps: [
                "Make sure the phone and the Mac are on the same Wi-Fi network.",
                "On the phone, open Developer options → Wireless debugging and switch it on.",
                "First time only: tap “Pair device with pairing code”. DroidMirror shows the phone under On This Network → click Pair… and type the 6-digit code.",
                "After that, DroidMirror finds the phone and reconnects by itself whenever Wireless debugging is on.",
             ],
             note: "Keep the phone unlocked while connecting; many phones turn Wi-Fi down when the screen is off. On Android 10 or older, plug in once and use “Switch USB Device to Wi-Fi”."),
        Page(symbol: "network",
             tint: .blue,
             title: "Allow Local Network access",
             intro: "macOS blocks apps from reaching devices on your Wi-Fi until you allow it. Without this, connecting fails with “No route to host”.",
             steps: [
                "Click Open Privacy Settings below.",
                "Find DroidMirror in the list and switch it on.",
                "If macOS asks “Allow DroidMirror to find devices on local networks?”, click Allow.",
             ],
             note: "After installing a new build of DroidMirror, check this switch again: macOS may treat a rebuilt app as new."),
    ]

    var body: some View {
        let current = pages[page]

        VStack(spacing: 0) {
            // Header
            VStack(spacing: 10) {
                Image(systemName: current.symbol)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(current.tint)
                    .frame(width: 64, height: 64)
                    .glassPanel(cornerRadius: 20, tint: current.tint.opacity(0.25))
                Text("Step \(page + 1) of \(pages.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(current.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(current.intro)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 28)
            .padding(.horizontal, 28)

            // Steps
            Card {
                ForEach(Array(current.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .frame(width: 20, height: 20)
                            .glassCapsule(tint: current.tint.opacity(0.35))
                        Text(step)
                            .font(.system(size: 12.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if page == 2 {
                    Button {
                        openLocalNetworkSettings()
                    } label: {
                        Label("Open Privacy Settings", systemImage: "lock.shield")
                    }
                    .secondaryButtonStyle()
                    .padding(.top, 4)
                }
                if let note = current.note {
                    Label(note, systemImage: "lightbulb")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)

            Spacer(minLength: 16)

            // Footer
            HStack {
                if page == 0 {
                    Button("Skip") { finish() }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Back") { withAnimation(.easeInOut(duration: 0.25)) { page -= 1 } }
                        .secondaryButtonStyle()
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(pages.indices, id: \.self) { i in
                        Circle()
                            .fill(i == page ? Color.primary.opacity(0.7) : Color.primary.opacity(0.2))
                            .frame(width: 7, height: 7)
                    }
                }
                Spacer()
                Button(page == pages.count - 1 ? "Done" : "Next") {
                    if page == pages.count - 1 { finish() } else { withAnimation(.easeInOut(duration: 0.25)) { page += 1 } }
                }
                .primaryButtonStyle()
                .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 480, height: 560)
        .glassGroup(spacing: 14)
        .background(GlassBackdrop())
    }

    private func finish() {
        hasCompletedTour = true
        dismiss()
    }

    private func openLocalNetworkSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork",
            "x-apple.systempreferences:com.apple.preference.security",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }
}
