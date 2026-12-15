import Foundation

enum ADBError: LocalizedError {
    case commandFailed(String)
    case noIPAddress
    case invalidScreenshot

    var errorDescription: String? {
        switch self {
        case .commandFailed(let message): return message
        case .noIPAddress: return "Couldn't find the phone's Wi-Fi IP address. Is Wi-Fi turned on and connected?"
        case .invalidScreenshot: return "The phone returned an empty or invalid screenshot."
        }
    }
}

/// Thin async wrapper over the `adb` command line.
struct ADBClient {
    let executable: URL
    let environment: [String: String]

    @discardableResult
    func run(_ args: [String], timeout: TimeInterval = 20) async throws -> ProcessResult {
        try await ProcessRunner.run(executable, args, environment: environment, timeout: timeout)
    }

    func devices() async throws -> (devices: [AndroidDevice], raw: ProcessResult) {
        let result = try await run(["devices", "-l"], timeout: 10)
        return (AndroidDevice.parse(result.out), result)
    }

    /// Detects the phone's Wi-Fi IPv4 address.
    func wifiIPAddress(serial: String) async throws -> String {
        let route = try await run(["-s", serial, "shell", "ip", "route"], timeout: 8)
        // e.g. "192.168.1.0/24 dev wlan0 proto kernel scope link src 192.168.1.23"
        let lines = route.out.split(whereSeparator: \.isNewline).map(String.init)
        let preferred = lines.first { $0.contains("wlan") } ?? lines.first { $0.contains(" src ") }
        if let line = preferred, let ip = Self.value(after: "src", in: line), Self.isIPv4(ip) {
            return ip
        }
        // Fallback: read wlan0's address directly.
        let addr = try await run(["-s", serial, "shell", "ip", "-f", "inet", "addr", "show", "wlan0"], timeout: 8)
        if let inet = Self.value(after: "inet", in: addr.out),
           let ip = inet.split(separator: "/").first.map(String.init), Self.isIPv4(ip) {
            return ip
        }
        throw ADBError.noIPAddress
    }

    func enableTCPIP(serial: String, port: Int = 5555) async throws -> ProcessResult {
        let result = try await run(["-s", serial, "tcpip", String(port)], timeout: 10)
        guard result.succeeded else { throw ADBError.commandFailed(result.combined) }
        return result
    }

    /// `adb connect` exits 0 even when it fails, so judge by its output.
    func connect(_ address: String) async throws -> ProcessResult {
        let result = try await run(["connect", address], timeout: 12)
        let text = result.combined.lowercased()
        if text.contains("connected to") && !text.contains("cannot") && !text.contains("failed") {
            return result
        }
        throw ADBError.commandFailed(result.combined.isEmpty ? "adb connect \(address) failed" : result.combined)
    }

    func disconnect(_ address: String) async throws -> ProcessResult {
        try await run(["disconnect", address], timeout: 8)
    }

    func pair(_ address: String, code: String) async throws -> ProcessResult {
        let result = try await run(["pair", address, code], timeout: 20)
        guard result.combined.lowercased().contains("successfully paired") else {
            throw ADBError.commandFailed(result.combined.isEmpty ? "adb pair \(address) failed" : result.combined)
        }
        return result
    }

    func keyEvent(serial: String, key: AndroidKey) async throws -> ProcessResult {
        try await run(["-s", serial, "shell", "input", "keyevent", String(key.rawValue)], timeout: 8)
    }

    func screenshot(serial: String) async throws -> Data {
        let result = try await run(["-s", serial, "exec-out", "screencap", "-p"], timeout: 20)
        let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
        guard result.succeeded, result.stdout.count > 8, Array(result.stdout.prefix(4)) == pngSignature else {
            if !result.err.isEmpty { throw ADBError.commandFailed(result.err) }
            throw ADBError.invalidScreenshot
        }
        return result.stdout
    }

    /// Phones announcing Wireless debugging on the local network.
    func discoveredServices() async throws -> [DiscoveredService] {
        DiscoveredService.parse(try await run(["mdns", "services"], timeout: 6).out)
    }

    func version() async -> String? {
        guard let result = try? await run(["version"], timeout: 5) else { return nil }
        return result.out.split(whereSeparator: \.isNewline).first.map(String.init)
    }

    // MARK: Parsing helpers

    private static func value(after keyword: String, in text: String) -> String? {
        let tokens = text.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).map(String.init)
        guard let idx = tokens.firstIndex(of: keyword), idx + 1 < tokens.count else { return nil }
        return tokens[idx + 1]
    }

    private static func isIPv4(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil } && !s.hasPrefix("127.")
    }
}
