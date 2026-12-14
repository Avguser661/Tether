import SwiftUI

/// Cheat sheet for the shortcuts that work inside scrcpy's mirror window.
/// Taken from `scrcpy --help` (scrcpy 5). The modifier is left ⌘ or left ⌥.
struct ShortcutsView: View {
    private struct Shortcut: Identifiable {
        let keys: [String]
        let action: String
        var id: String { action }
    }

    private struct ShortcutGroup: Identifiable {
        let title: String
        let symbol: String
        let items: [Shortcut]
        var id: String { title }
    }

    private let groups: [ShortcutGroup] = [
        ShortcutGroup(title: "Phone Buttons", symbol: "iphone", items: [
            Shortcut(keys: ["⌘", "H"], action: "Home"),
            Shortcut(keys: ["⌘", "B"], action: "Back"),
            Shortcut(keys: ["⌘", "S"], action: "Recent apps"),
            Shortcut(keys: ["⌘", "M"], action: "Menu"),
            Shortcut(keys: ["⌘", "P"], action: "Power (screen on / off)"),
            Shortcut(keys: ["⌘", "↑"], action: "Volume up"),
            Shortcut(keys: ["⌘", "↓"], action: "Volume down"),
            Shortcut(keys: ["⌘", "N"], action: "Open notifications"),
            Shortcut(keys: ["⇧", "⌘", "N"], action: "Close notifications"),
        ]),
        ShortcutGroup(title: "Mirror Window", symbol: "macwindow", items: [
            Shortcut(keys: ["⌘", "F"], action: "Full screen"),
            Shortcut(keys: ["⌘", "G"], action: "Pixel-perfect size (1:1)"),
            Shortcut(keys: ["⌘", "W"], action: "Remove black borders"),
            Shortcut(keys: ["⌘", "←"], action: "Rotate window left"),
            Shortcut(keys: ["⌘", "→"], action: "Rotate window right"),
            Shortcut(keys: ["⌘", "R"], action: "Rotate the phone's screen"),
            Shortcut(keys: ["⌘", "Z"], action: "Pause the picture"),
            Shortcut(keys: ["⇧", "⌘", "Z"], action: "Resume the picture"),
            Shortcut(keys: ["⌘", "Q"], action: "Stop mirroring"),
        ]),
        ShortcutGroup(title: "Phone Screen", symbol: "iphone.slash", items: [
            Shortcut(keys: ["⌘", "O"], action: "Turn phone screen off, keep mirroring"),
            Shortcut(keys: ["⇧", "⌘", "O"], action: "Turn phone screen back on"),
        ]),
        ShortcutGroup(title: "Clipboard", symbol: "doc.on.clipboard", items: [
            Shortcut(keys: ["⌘", "C"], action: "Copy on the phone"),
            Shortcut(keys: ["⌘", "X"], action: "Cut on the phone"),
            Shortcut(keys: ["⌘", "V"], action: "Paste your Mac's clipboard"),
            Shortcut(keys: ["⇧", "⌘", "V"], action: "Type your Mac's clipboard as keystrokes"),
        ]),
        ShortcutGroup(title: "Mouse & Trackpad", symbol: "computermouse", items: [
            Shortcut(keys: ["Right-click"], action: "Back (or wake the screen)"),
            Shortcut(keys: ["Middle-click"], action: "Home"),
            Shortcut(keys: ["⌃", "Drag"], action: "Pinch to zoom / rotate"),
            Shortcut(keys: ["⇧", "Drag"], action: "Two-finger slide (tilt)"),
            Shortcut(keys: ["Double-click border"], action: "Remove black borders"),
        ]),
        ShortcutGroup(title: "Files", symbol: "arrow.down.doc", items: [
            Shortcut(keys: ["Drop .apk"], action: "Install the app on the phone"),
            Shortcut(keys: ["Drop file"], action: "Copy it to the phone's Download folder"),
        ]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mirror Window Shortcuts")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text("Use these while the mirror window is in front. ⌘ means the left Command key; the left Option key (⌥) works too, if macOS takes a ⌘ shortcut first.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14, alignment: .top),
                                    GridItem(.flexible(), spacing: 14, alignment: .top)],
                          alignment: .leading, spacing: 14) {
                    ForEach(groups) { group in
                        Card {
                            Label(group.title, systemImage: group.symbol)
                                .font(.system(size: 13, weight: .semibold))
                            VStack(alignment: .leading, spacing: 7) {
                                ForEach(group.items) { item in
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Text(item.action)
                                            .font(.system(size: 12))
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 8)
                                        KeyCombo(keys: item.keys)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(22)
            .padding(.top, 10)
            .glassGroup(spacing: 14)
        }
        .frame(minWidth: 640, idealWidth: 700, minHeight: 520, idealHeight: 640)
        .background(GlassBackdrop())
    }
}

private struct KeyCombo: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: key.count > 2 ? 10.5 : 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, key.count > 2 ? 8 : 0)
                    .frame(minWidth: 24, minHeight: 22)
                    .glassCapsule()
            }
        }
        .fixedSize()
    }
}
