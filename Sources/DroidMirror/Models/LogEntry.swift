import Foundation

struct LogEntry: Identifiable, Equatable {
    enum Source: String {
        case app, adb, scrcpy
    }

    enum Level {
        case info, warning, error, hint
    }

    let id = UUID()
    let date = Date()
    let source: Source
    let level: Level
    let message: String

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var timestamp: String { Self.timeFormatter.string(from: date) }

    var plainText: String { "[\(timestamp)] [\(source.rawValue)] \(message)" }
}

/// Turns raw adb/scrcpy error text into a plain-language explanation.
enum LogHints {
    static func hint(for line: String) -> String? {
        let l = line.lowercased()
        if l.contains("unauthorized") {
            return "Unauthorized USB Debugging — check phone screen and tap “Allow” on the USB debugging prompt."
        }
        if l.contains("could not find any adb device") || l.contains("no devices/emulators found") {
            return "No device found — check the cable and make sure USB debugging is enabled in Developer options."
        }
        if l.contains("more than one device") {
            return "Several devices are connected — pick one in the device list."
        }
        if l.contains("device offline") || l.contains("device still connecting") {
            return "Device is offline — unplug and replug it, or toggle USB debugging off and on."
        }
        if l.contains("connection refused") || l.contains("failed to connect") || l.contains("cannot connect") || l.contains("no route to host") {
            return "Couldn't reach the phone over Wi-Fi — make sure the Mac and phone share a network and the port is right."
        }
        if l.contains("failed: wrong password") || l.contains("failed to pair") || l.contains("protocol fault") && l.contains("pair") {
            return "Pairing failed — double-check the 6-digit code and the pairing port shown on the phone."
        }
        if l.contains("audio") && (l.contains("not supported") || l.contains("disabled") || l.contains("could not")) {
            return "Audio forwarding needs Android 11 or later; mirroring continues without sound."
        }
        if l.contains("server connection failed") || l.contains("could not push") {
            return "scrcpy couldn't start its helper on the phone — reconnect the device and try again."
        }
        if l.contains("encoder") && l.contains("error") {
            return "The phone's video encoder failed — try a lower resolution or bitrate."
        }
        return nil
    }
}
