import AppKit
import Foundation

/// Checks whether a newer scrcpy (and Android platform-tools) is available and
/// upgrades them through Homebrew.
@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()

    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(latest: String)
        case upgrading
        case failed(String)
    }

    @Published private(set) var status: Status = .idle
    /// Latest platform-tools version when Homebrew says the installed cask is outdated.
    @Published private(set) var platformToolsUpdate: String?
    @Published private(set) var lastChecked: Date?
    /// The version the user chose "Later" for; its banner stays hidden.
    @Published private(set) var dismissedVersion: String?

    static let releasesURL = URL(string: "https://github.com/Genymobile/scrcpy/releases/latest")!
    private let defaults = UserDefaults.standard
    private let checkInterval: TimeInterval = 24 * 60 * 60

    private init() {
        lastChecked = defaults.object(forKey: "lastUpdateCheck") as? Date
        dismissedVersion = defaults.string(forKey: "dismissedScrcpyVersion")
    }

    var latestVersion: String? {
        if case .available(let latest) = status { return latest }
        return nil
    }

    var showsBanner: Bool {
        guard let latest = latestVersion else { return status == .upgrading }
        return latest != dismissedVersion
    }

    var brewURL: URL? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
            .first(where: BinaryLocator.isExecutable)
            .map { URL(fileURLWithPath: $0) }
    }

    /// True when the scrcpy we run was installed by Homebrew, so `brew upgrade` can update it.
    var isBrewManaged: Bool {
        guard brewURL != nil, let url = AppState.shared.scrcpyURL else { return false }
        return url.resolvingSymlinksInPath().path.contains("/Cellar/scrcpy/")
    }

    // MARK: Checking

    /// Checks at most once a day.
    func checkIfDue() async {
        if let lastChecked, Date().timeIntervalSince(lastChecked) < checkInterval { return }
        await check(manual: false)
    }

    func check(manual: Bool) async {
        guard status != .checking, status != .upgrading else { return }
        status = .checking

        let installed = AppState.shared.scrcpyVersion
        var latest = await latestFromGitHub()
        if latest == nil { latest = await brewInfo(formula: true, name: "scrcpy")?.latest }
        platformToolsUpdate = await platformToolsLatestIfOutdated()

        lastChecked = Date()
        defaults.set(lastChecked, forKey: "lastUpdateCheck")

        guard let installed, let latest else {
            status = .failed("Couldn't check for scrcpy updates. Check your internet connection.")
            if manual { alert("Couldn't check for updates", "Check your internet connection and try again.") }
            return
        }

        if Self.isNewer(latest, than: installed) {
            status = .available(latest: latest)
            AppState.shared.log(.app, "scrcpy \(latest) is available (you have \(installed)).", .hint)
            if manual, dismissedVersion == latest { dismissedVersion = nil; defaults.removeObject(forKey: "dismissedScrcpyVersion") }
        } else {
            status = .upToDate
            if manual {
                let extra = platformToolsUpdate.map { " Android platform-tools \($0) is available, though." } ?? ""
                alert("You're up to date", "scrcpy \(installed) is the newest version.\(extra)")
            }
        }
    }

    func dismissBanner() {
        guard let latest = latestVersion else { return }
        dismissedVersion = latest
        defaults.set(latest, forKey: "dismissedScrcpyVersion")
    }

    // MARK: Upgrading

    func upgrade() async {
        guard let brew = brewURL, status != .upgrading else { return }
        let state = AppState.shared
        if state.isMirroring { await state.stopMirroring() }

        status = .upgrading
        state.log(.app, "Updating with Homebrew… this can take a minute.")
        var env = ToolEnvironment.make(adb: state.adbURL, scrcpy: state.scrcpyURL)
        env["HOMEBREW_NO_ENV_HINTS"] = "1"
        env["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"

        var ok = true
        var commands: [[String]] = [["upgrade", "scrcpy"]]
        if platformToolsUpdate != nil { commands.append(["upgrade", "--cask", "android-platform-tools"]) }
        for args in commands {
            state.log(.app, "$ brew \(args.joined(separator: " "))")
            do {
                let result = try await ProcessRunner.run(brew, args, environment: env, timeout: 900)
                for line in result.combined.split(whereSeparator: \.isNewline).suffix(12) {
                    state.log(.app, String(line))
                }
                if !result.succeeded { ok = false }
            } catch {
                state.log(.app, "brew failed: \(error.localizedDescription)", .error)
                ok = false
            }
        }

        await state.detectBinaries()
        status = .idle
        if ok {
            state.log(.app, "Update finished: scrcpy \(state.scrcpyVersion ?? "?").")
            NotificationService.post(title: "Update finished", body: "scrcpy \(state.scrcpyVersion ?? "") is installed.")
        } else {
            state.log(.app, "The update didn't finish. See the lines above, or run “brew upgrade scrcpy” in Terminal.", .error)
        }
        await check(manual: false)
    }

    // MARK: Sources

    private func latestFromGitHub() async -> String? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/Genymobile/scrcpy/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DroidMirror", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return nil }
        return tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }

    private struct BrewInfo { let installed: String?; let latest: String?; let outdated: Bool }

    private func brewInfo(formula: Bool, name: String) async -> BrewInfo? {
        guard let brew = brewURL else { return nil }
        let args = ["info", "--json=v2", formula ? "--formula" : "--cask", name]
        guard let result = try? await ProcessRunner.run(brew, args, environment: ToolEnvironment.make(adb: nil, scrcpy: nil), timeout: 30),
              result.succeeded,
              let json = try? JSONSerialization.jsonObject(with: result.stdout) as? [String: Any],
              let entry = (json[formula ? "formulae" : "casks"] as? [[String: Any]])?.first else { return nil }
        if formula {
            let latest = (entry["versions"] as? [String: Any])?["stable"] as? String
            let installed = ((entry["installed"] as? [[String: Any]])?.first)?["version"] as? String
            return BrewInfo(installed: installed, latest: latest, outdated: entry["outdated"] as? Bool ?? false)
        } else {
            return BrewInfo(installed: entry["installed"] as? String, latest: entry["version"] as? String,
                            outdated: entry["outdated"] as? Bool ?? false)
        }
    }

    private func platformToolsLatestIfOutdated() async -> String? {
        guard let info = await brewInfo(formula: false, name: "android-platform-tools"),
              info.installed != nil, info.outdated else { return nil }
        return info.latest
    }

    // MARK: Helpers

    /// "5.1" vs "5.0.1" → true.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.split(whereSeparator: { $0 == "." || $0 == "-" }).map { Int($0.filter(\.isNumber)) ?? 0 }
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private func alert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
