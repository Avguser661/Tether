import SwiftUI

/// The one rename dialog, shown whenever `AppState.renameTarget` is set
/// (from the device list, the mirroring card, Recent, or Mirror → Rename Device…).
struct RenameDialog: ViewModifier {
    @ObservedObject var state: AppState
    @ViewState private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert(
                "Rename Device",
                isPresented: Binding(
                    get: { state.renameTarget != nil },
                    set: { if !$0 { state.renameTarget = nil } }
                ),
                presenting: state.renameTarget
            ) { target in
                TextField(target.defaultName, text: $draft)
                Button("Save") {
                    let name = draft.trimmingCharacters(in: .whitespaces)
                    state.setNickname(name == target.defaultName ? "" : name, for: target.key)
                }
                .keyboardShortcut(.defaultAction)
                if state.nicknames[target.key] != nil {
                    Button("Use Model Name") { state.setNickname("", for: target.key) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { target in
                Text("Shown in DroidMirror and as the mirror window's title. Model: \(target.defaultName)")
            }
            .onChange(of: state.renameTarget) { target in
                if let target { draft = target.currentName }
            }
    }
}
