import Foundation

/// How a device is attached to adb.
enum ConnectionType: String, Codable {
    case usb
    case wifi

    var label: String { self == .usb ? "USB" : "Wi-Fi" }
    var symbol: String { self == .usb ? "cable.connector" : "wifi" }
}

/// The state column of `adb devices -l`.
enum DeviceState: Equatable {
    case device
    case unauthorized
    case offline
    case other(String)

    init(raw: String) {
        switch raw {
        case "device": self = .device
        case "unauthorized": self = .unauthorized
        case "offline": self = .offline
        default: self = .other(raw)
        }
    }

    var label: String {
        switch self {
        case .device: return "Ready"
        case .unauthorized: return "Unauthorized"
        case .offline: return "Offline"
        case .other(let raw): return raw.capitalized
        }
    }
}

/// One row of `adb devices -l`.
struct AndroidDevice: Identifiable, Equatable {
    let serial: String
    let state: DeviceState
    let model: String?
    let product: String?
    let deviceCodename: String?
    let transportID: String?

    var id: String { serial }

    var isReady: Bool { state == .device }

    var connectionType: ConnectionType {
        // TCP/IP devices appear as host:port; Android 11+ wireless debugging
        // devices discovered via mDNS appear as "adb-<id>._adb-tls-connect._tcp".
        if serial.contains("._adb-tls-connect") || serial.hasPrefix("adb-") { return .wifi }
        if serial.contains(":") && !serial.hasPrefix("emulator-") { return .wifi }
        return .usb
    }

    /// "Pixel_7_Pro" -> "Pixel 7 Pro"
    var friendlyModel: String {
        if let model, !model.isEmpty { return model.replacingOccurrences(of: "_", with: " ") }
        if let product, !product.isEmpty { return product.replacingOccurrences(of: "_", with: " ") }
        return state == .unauthorized ? "Unauthorized device" : "Android device"
    }

    /// True for the "adb-<id>._adb-tls-connect._tcp" name adb gives a phone it found via mDNS.
    var isMDNSAlias: Bool { serial.contains("._adb-tls-connect") }

    /// The phone's permanent serial, when it can be read from this entry alone
    /// (USB serials and mDNS aliases; an ip:port entry needs the discovery list).
    var hardwareSerial: String? {
        if isMDNSAlias { return DiscoveredService.hardwareSerial(fromServiceName: serial) }
        return connectionType == .usb ? serial : nil
    }

    /// Parses the output of `adb devices -l`, hiding duplicate entries for the same phone.
    static func parse(_ output: String) -> [AndroidDevice] {
        let all = parseAll(output)
        // A phone connected by IP is often also listed under its mDNS name.
        // Keep the ip:port entry and drop the alias when they look like the same device.
        return all.filter { device in
            guard device.isMDNSAlias else { return true }
            return !all.contains { other in
                !other.isMDNSAlias && other.connectionType == .wifi
                    && other.model == device.model && other.deviceCodename == device.deviceCodename
            }
        }
    }

    private static func parseAll(_ output: String) -> [AndroidDevice] {
        output
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("List of devices") && !$0.hasPrefix("*") }
            .compactMap { line -> AndroidDevice? in
                let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
                guard tokens.count >= 2 else { return nil }
                var props: [String: String] = [:]
                var stateTokens: [String] = []
                for token in tokens.dropFirst() {
                    if let idx = token.firstIndex(of: ":") {
                        props[String(token[..<idx])] = String(token[token.index(after: idx)...])
                    } else if props.isEmpty {
                        stateTokens.append(token)
                    }
                }
                // "no permissions (...)" spans several tokens; keep it readable.
                let rawState = stateTokens.first == "no" ? "no permissions" : (stateTokens.first ?? "unknown")
                return AndroidDevice(
                    serial: tokens[0],
                    state: DeviceState(raw: rawState),
                    model: props["model"],
                    product: props["product"],
                    deviceCodename: props["device"],
                    transportID: props["transport_id"]
                )
            }
    }
}
