import Foundation

/// A phone announcing Wireless debugging over mDNS/Bonjour, from `adb mdns services`.
struct DiscoveredService: Identifiable, Equatable {
    enum Kind: Equatable {
        /// `_adb-tls-connect._tcp`: ready to connect (already paired).
        case connect
        /// `_adb-tls-pairing._tcp`: the phone is showing its "Pair with code" screen.
        case pairing
    }

    /// e.g. "adb-R83Y70WSTDW-7Dog6I"
    let name: String
    let kind: Kind
    let host: String
    let port: Int

    var id: String { "\(name)|\(kind)" }
    var address: String { "\(host):\(port)" }
    var hardwareSerial: String? { Self.hardwareSerial(fromServiceName: name) }

    /// "adb-R83Y70WSTDW-7Dog6I" (optionally followed by "._adb-tls-connect._tcp") → "R83Y70WSTDW".
    /// That's the phone's USB serial, so it identifies the phone across USB, IPs and ports.
    static func hardwareSerial(fromServiceName raw: String) -> String? {
        var name = raw
        if let dot = name.range(of: "._adb") { name = String(name[..<dot.lowerBound]) }
        guard name.hasPrefix("adb-") else { return nil }
        let rest = name.dropFirst(4)
        guard let dash = rest.lastIndex(of: "-") else { return nil }
        let serial = String(rest[..<dash])
        return serial.isEmpty ? nil : serial
    }

    /// Parses lines like "adb-R83Y70WSTDW-7Dog6I\t_adb-tls-connect._tcp\t192.168.8.16:33117".
    static func parse(_ output: String) -> [DiscoveredService] {
        output.split(whereSeparator: \.isNewline).compactMap { line -> DiscoveredService? in
            let cols = line.split(whereSeparator: { $0 == "\t" || $0 == " " }).map(String.init)
            guard cols.count >= 3 else { return nil }
            let kind: Kind
            if cols[1].contains("_adb-tls-connect") { kind = .connect }
            else if cols[1].contains("_adb-tls-pairing") { kind = .pairing }
            else { return nil }
            let (host, port) = SavedEndpoint.split(cols[2])
            guard let port, !host.isEmpty, !host.contains(":") else { return nil } // IPv4 only
            return DiscoveredService(name: cols[0], kind: kind, host: host, port: port)
        }
    }
}
