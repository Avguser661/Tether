import Foundation

/// Finds `adb` and `scrcpy`. GUI apps launched from Finder get a minimal PATH
/// (/usr/bin:/bin:/usr/sbin:/sbin), so Homebrew locations are checked explicitly
/// and the user's login-shell PATH is consulted as well.
enum BinaryLocator {
    static let standardDirectories: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/opt/local/bin",
        NSHomeDirectory() + "/Library/Android/sdk/platform-tools",
    ]

    static func searchDirectories() async -> [String] {
        var dirs = standardDirectories
        dirs += pathEntries(ProcessInfo.processInfo.environment["PATH"])
        dirs += pathEntries(await loginShellPATH())
        // De-duplicate while keeping order.
        var seen = Set<String>()
        return dirs.filter { seen.insert($0).inserted }
    }

    static func locate(_ name: String, customPath: String, in directories: [String]) -> URL? {
        let custom = (customPath as NSString).expandingTildeInPath
        if !custom.isEmpty, isExecutable(custom) {
            return URL(fileURLWithPath: custom)
        }
        for dir in directories {
            let candidate = (dir as NSString).appendingPathComponent(name)
            if isExecutable(candidate) { return URL(fileURLWithPath: candidate) }
        }
        return nil
    }

    static func isExecutable(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
            && !isDir.boolValue
            && FileManager.default.isExecutableFile(atPath: path)
    }

    private static func pathEntries(_ path: String?) -> [String] {
        (path ?? "").split(separator: ":").map(String.init).filter { !$0.isEmpty }
    }

    private static func loginShellPATH() async -> String? {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        guard isExecutable(shell) else { return nil }
        let result = try? await ProcessRunner.run(
            URL(fileURLWithPath: shell),
            ["-l", "-c", "printf '%s' \"$PATH\""],
            timeout: 4
        )
        guard let result, result.succeeded else { return nil }
        // Shell startup files may print banners; the PATH is the last line.
        return result.out.split(whereSeparator: \.isNewline).last.map(String.init)
    }
}

/// Environment handed to adb/scrcpy so scrcpy finds the same adb we use.
enum ToolEnvironment {
    static func make(adb: URL?, scrcpy: URL?) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        var dirs: [String] = []
        if let adb { dirs.append(adb.deletingLastPathComponent().path) }
        if let scrcpy { dirs.append(scrcpy.deletingLastPathComponent().path) }
        dirs += BinaryLocator.standardDirectories
        dirs.append(env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        env["PATH"] = dirs.joined(separator: ":")
        if let adb { env["ADB"] = adb.path }
        return env
    }
}
