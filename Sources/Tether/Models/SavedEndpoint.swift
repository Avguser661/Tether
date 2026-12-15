import Foundation

/// A wireless endpoint the user has connected to or paired with before.
struct SavedEndpoint: Codable, Identifiable, Equatable {
    var host: String
    /// The adb connect port. `nil` when only pairing happened (the connect
    /// port on Android 11+ differs from the pairing port and changes often).
    var port: Int?
    var modelName: String?
    /// The phone's mDNS name ("adb-<serial>-<id>") when known; lets us follow port changes.
    var serviceName: String?
    var lastUsed: Date

    var id: String { host }
    var address: String? { port.map { "\(host):\($0)" } }

    /// Splits "192.168.1.5:5555" into host and port. A bare host gets no port.
    static func split(_ address: String) -> (host: String, port: Int?) {
        let trimmed = address.trimmingCharacters(in: .whitespaces)
        if let idx = trimmed.lastIndex(of: ":"), let port = Int(trimmed[trimmed.index(after: idx)...]) {
            return (String(trimmed[..<idx]), port)
        }
        return (trimmed, nil)
    }
}
