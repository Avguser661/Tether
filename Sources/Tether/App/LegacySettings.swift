import Foundation

/// The app was called DroidMirror (bundle id app.droidmirror.DroidMirror) before it became
/// Tether. Copies saved phones, nicknames and settings across once, so nothing is lost.
enum LegacySettings {
    private static let oldDomain = "app.droidmirror.DroidMirror"
    private static let doneKey = "migratedFromDroidMirror"

    static func migrate() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }
        guard let old = defaults.persistentDomain(forName: oldDomain) else { return }
        for (key, value) in old where defaults.object(forKey: key) == nil {
            // Window frames and other AppKit state belong to the old window names; skip them.
            if key.hasPrefix("NS") { continue }
            defaults.set(value, forKey: key)
        }
    }
}
