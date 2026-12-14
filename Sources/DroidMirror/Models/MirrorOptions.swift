import Foundation

enum MirrorResolution: String, CaseIterable, Identifiable, Codable {
    case native
    case p1080
    case p720

    var id: String { rawValue }

    var label: String {
        switch self {
        case .native: return "Auto"
        case .p1080: return "1080p"
        case .p720: return "720p"
        }
    }

    var arguments: [String] {
        switch self {
        case .native: return []
        case .p1080: return ["-m", "1080"]
        case .p720: return ["-m", "720"]
        }
    }
}

enum MirrorBitrate: Int, CaseIterable, Identifiable, Codable {
    case mbps4 = 4
    case mbps8 = 8
    case mbps16 = 16

    var id: Int { rawValue }
    var label: String { "\(rawValue) Mbps" }
    var arguments: [String] { ["-b", "\(rawValue)M"] }
}

/// User-facing scrcpy toggles, persisted as JSON in UserDefaults.
struct MirrorOptions: Codable, Equatable {
    /// Lock the mirror to the phone's natural (portrait) orientation, like iPhone Mirroring.
    var keepPortrait = true
    var turnScreenOff = false
    var stayAwake = true
    var alwaysOnTop = false
    var forwardAudio = true
    var borderless = false
    var resolution: MirrorResolution = .native
    var bitrate: MirrorBitrate = .mbps8

    init() {}

    /// Tolerates settings saved by older versions that lack newer keys.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MirrorOptions()
        keepPortrait = try c.decodeIfPresent(Bool.self, forKey: .keepPortrait) ?? d.keepPortrait
        turnScreenOff = try c.decodeIfPresent(Bool.self, forKey: .turnScreenOff) ?? d.turnScreenOff
        stayAwake = try c.decodeIfPresent(Bool.self, forKey: .stayAwake) ?? d.stayAwake
        alwaysOnTop = try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? d.alwaysOnTop
        forwardAudio = try c.decodeIfPresent(Bool.self, forKey: .forwardAudio) ?? d.forwardAudio
        borderless = try c.decodeIfPresent(Bool.self, forKey: .borderless) ?? d.borderless
        resolution = try c.decodeIfPresent(MirrorResolution.self, forKey: .resolution) ?? d.resolution
        bitrate = try c.decodeIfPresent(MirrorBitrate.self, forKey: .bitrate) ?? d.bitrate
    }

    /// - Parameter scrcpyMajorVersion: picks the right orientation flag
    ///   (`--capture-orientation` since 3.0, `--lock-video-orientation` before).
    func arguments(serial: String, windowTitle: String, recordTo: URL?, scrcpyMajorVersion: Int?) -> [String] {
        var args = ["--serial", serial, "--window-title", windowTitle]
        if keepPortrait {
            if let major = scrcpyMajorVersion, major < 3 {
                args.append("--lock-video-orientation=0")
            } else {
                args.append("--capture-orientation=@0")
            }
        }
        if turnScreenOff { args.append("--turn-screen-off") }
        if stayAwake { args.append("--stay-awake") }
        if alwaysOnTop { args.append("--always-on-top") }
        if !forwardAudio { args.append("--no-audio") }
        if borderless { args.append("--window-borderless") }
        args += resolution.arguments
        args += bitrate.arguments
        if let recordTo { args += ["--record", recordTo.path] }
        return args
    }
}

/// Live state of the mirroring session.
enum MirrorStatus: Equatable {
    case disconnected
    case connecting
    case active

    var label: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting…"
        case .active: return "Active"
        }
    }
}

/// Android key codes sent through `adb shell input keyevent`.
enum AndroidKey: Int, CaseIterable, Identifiable {
    case back = 4
    case home = 3
    case recents = 187
    case volumeDown = 25
    case volumeUp = 24
    case power = 26

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .home: return "Home"
        case .back: return "Back"
        case .recents: return "Recents"
        case .power: return "Power"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .back: return "arrow.uturn.backward"
        case .recents: return "square.on.square"
        case .power: return "power"
        case .volumeUp: return "speaker.plus"
        case .volumeDown: return "speaker.minus"
        }
    }
}
