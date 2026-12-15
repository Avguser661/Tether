import AppKit
import Network
import SwiftUI

/// Single source of truth for the UI: binaries, devices, mirroring session, logs.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    private enum Keys {
        static let customADB = "customADBPath"
        static let customScrcpy = "customScrcpyPath"
        static let options = "mirrorOptions"
        static let nicknames = "deviceNicknames"
        static let endpoints = "savedEndpoints"
        static let lastSerial = "lastSelectedSerial"
        static let autoReconnect = "autoReconnectWireless"
    }

    private let defaults = UserDefaults.standard

    // MARK: Binaries
    @Published private(set) var adbURL: URL?
    @Published private(set) var scrcpyURL: URL?
    /// Installed scrcpy version, e.g. "5.0.1".
    @Published private(set) var scrcpyVersion: String?
    var scrcpyMajorVersion: Int? { scrcpyVersion?.split(separator: ".").first.flatMap { Int($0) } }
    /// Shows the setup guide sheet.
    @Published var showSetupTour = false
    @Published private(set) var isDetecting = false
    @Published private(set) var hasCheckedBinaries = false
    @Published var customADBPath: String {
        didSet { defaults.set(customADBPath, forKey: Keys.customADB) }
    }
    @Published var customScrcpyPath: String {
        didSet { defaults.set(customScrcpyPath, forKey: Keys.customScrcpy) }
    }

    // MARK: Devices
    @Published private(set) var devices: [AndroidDevice] = []
    @Published var selectedSerial: String? {
        didSet { defaults.set(selectedSerial, forKey: Keys.lastSerial) }
    }
    @Published private(set) var nicknames: [String: String]
    @Published private(set) var savedEndpoints: [SavedEndpoint]

    // MARK: Mirroring
    @Published private(set) var status: MirrorStatus = .disconnected
    @Published private(set) var isRecording = false
    @Published private(set) var mirroringSerial: String?
    @Published private(set) var isTransitioning = false
    @Published var options: MirrorOptions {
        didSet {
            if let data = try? JSONEncoder().encode(options) { defaults.set(data, forKey: Keys.options) }
        }
    }

    // MARK: Wireless
    @Published private(set) var wirelessActivity: String?

    // MARK: Console
    @Published private(set) var logs: [LogEntry] = []
    @Published var consoleExpanded = false

    // MARK: Renaming
    struct RenameTarget: Identifiable, Equatable {
        /// Serial or ip:port the nickname is stored under.
        let key: String
        /// Name used when there's no nickname (the phone's model).
        let defaultName: String
        /// The name shown right now, to prefill the dialog.
        let currentName: String
        var id: String { key }
    }
    /// Setting this shows the rename dialog.
    @Published var renameTarget: RenameTarget?

    private var session: ScrcpySession?
    private var pollTask: Task<Void, Never>?
    private var activationTask: Task<Void, Never>?
    private var warnedSerials = Set<String>()

    // MARK: Discovery
    /// Phones announcing Wireless debugging on this network.
    @Published private(set) var discoveredServices: [DiscoveredService] = []
    /// Reconnect phones we've connected to before whenever they show up.
    @Published var autoReconnect: Bool {
        didSet { defaults.set(autoReconnect, forKey: Keys.autoReconnect) }
    }
    private var lastAutoAttempt: [String: Date] = [:]
    private var pollCount = 0
    /// macOS Bonjour discovery; more reliable than adb's own mDNS, which can go stale.
    private let bonjour = BonjourDiscovery()
    private var bonjourServices: [DiscoveredService] = []
    private var isRefreshingDiscovery = false
    private var lastHint: (text: String, date: Date)?
    private let maxLogEntries = 1500

    private init() {
        customADBPath = defaults.string(forKey: Keys.customADB) ?? ""
        customScrcpyPath = defaults.string(forKey: Keys.customScrcpy) ?? ""
        selectedSerial = defaults.string(forKey: Keys.lastSerial)
        autoReconnect = defaults.object(forKey: Keys.autoReconnect) as? Bool ?? true
        nicknames = (defaults.dictionary(forKey: Keys.nicknames) as? [String: String]) ?? [:]
        if let data = defaults.data(forKey: Keys.endpoints),
           let saved = try? JSONDecoder().decode([SavedEndpoint].self, from: data) {
            savedEndpoints = saved
        } else {
            savedEndpoints = []
        }
        if let data = defaults.data(forKey: Keys.options),
           let saved = try? JSONDecoder().decode(MirrorOptions.self, from: data) {
            options = saved
        } else {
            options = MirrorOptions()
        }
    }

    // MARK: - Derived

    var binariesReady: Bool { adbURL != nil && scrcpyURL != nil }
    var selectedDevice: AndroidDevice? { devices.first { $0.serial == selectedSerial } }
    var isMirroring: Bool { status != .disconnected }

    func displayName(for device: AndroidDevice) -> String {
        nicknames[nicknameKey(for: device)] ?? nicknames[device.serial] ?? device.friendlyModel
    }

    /// Nicknames are stored under the phone's hardware serial when we can work it out,
    /// so a name follows the phone across USB, Wi-Fi and changing ports.
    func nicknameKey(for device: AndroidDevice) -> String {
        if let serial = device.hardwareSerial { return serial }
        if let service = discoveredServices.first(where: { $0.kind == .connect && $0.address == device.serial }),
           let serial = service.hardwareSerial { return serial }
        if let endpoint = savedEndpoints.first(where: { $0.address == device.serial }),
           let serial = endpoint.serviceName.flatMap(DiscoveredService.hardwareSerial(fromServiceName:)) { return serial }
        return device.serial
    }

    func displayName(for endpoint: SavedEndpoint) -> String {
        if let serial = endpoint.serviceName.flatMap(DiscoveredService.hardwareSerial(fromServiceName:)),
           let nickname = nicknames[serial] { return nickname }
        if let address = endpoint.address, let nickname = nicknames[address] { return nickname }
        return endpoint.modelName ?? endpoint.host
    }

    /// Best name for a phone seen on the network.
    func displayName(for service: DiscoveredService) -> String {
        if let serial = service.hardwareSerial, let nickname = nicknames[serial] { return nickname }
        if let device = devices.first(where: { isSamePhone($0, service) }) { return displayName(for: device) }
        if let endpoint = savedEndpoints.first(where: { $0.serviceName == service.name }) { return displayName(for: endpoint) }
        return "Android phone"
    }

    /// Whether this discovered phone is already in the device list (by IP, mDNS alias or USB).
    func isConnected(_ service: DiscoveredService) -> Bool {
        devices.contains { isSamePhone($0, service) && $0.isReady }
    }

    private func isSamePhone(_ device: AndroidDevice, _ service: DiscoveredService) -> Bool {
        if device.serial == service.address { return true }
        if let serial = service.hardwareSerial, device.hardwareSerial == serial { return true }
        return false
    }

    private var adb: ADBClient? {
        adbURL.map { ADBClient(executable: $0, environment: ToolEnvironment.make(adb: $0, scrcpy: scrcpyURL)) }
    }

    // MARK: - Binary detection

    func detectBinaries() async {
        isDetecting = true
        defer { isDetecting = false; hasCheckedBinaries = true }

        let dirs = await BinaryLocator.searchDirectories()
        for (custom, name) in [(customADBPath, "adb"), (customScrcpyPath, "scrcpy")]
        where !custom.isEmpty && !BinaryLocator.isExecutable((custom as NSString).expandingTildeInPath) {
            log(.app, "Custom \(name) path “\(custom)” isn't an executable file; falling back to auto-detection.", .warning)
        }
        adbURL = BinaryLocator.locate("adb", customPath: customADBPath, in: dirs)
        scrcpyURL = BinaryLocator.locate("scrcpy", customPath: customScrcpyPath, in: dirs)

        scrcpyVersion = await Self.version(of: scrcpyURL)

        log(.app, "adb: \(adbURL?.path ?? "not found") · scrcpy: \(scrcpyURL?.path ?? "not found")",
            binariesReady ? .info : .warning)

        if binariesReady {
            startPolling()
        } else {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    /// Parses "scrcpy 5.0.1 <url>" → "5.0.1".
    private static func version(of scrcpy: URL?) async -> String? {
        guard let scrcpy,
              let result = try? await ProcessRunner.run(scrcpy, ["--version"], timeout: 5) else { return nil }
        let tokens = result.combined.split(whereSeparator: { $0 == " " || $0.isNewline })
        guard let idx = tokens.firstIndex(of: "scrcpy"), idx + 1 < tokens.count else { return nil }
        return String(tokens[idx + 1])
    }

    // MARK: - Discovery & auto-reconnect

    func refreshDiscovery() async {
        guard let adb, !isRefreshingDiscovery else { return }
        isRefreshingDiscovery = true
        defer { isRefreshingDiscovery = false }

        // Prefer what macOS Bonjour resolved; add anything only adb knows about.
        let fromADB = (try? await adb.discoveredServices()) ?? []
        var found = bonjourServices
        for service in fromADB where !found.contains(where: { $0.id == service.id }) {
            found.append(service)
        }
        if found != discoveredServices { discoveredServices = found }

        for service in found where service.kind == .connect {
            // Older saved entries only know the IP: learn the phone's mDNS name.
            if let index = savedEndpoints.firstIndex(where: { $0.serviceName == nil && $0.host == service.host }),
               !savedEndpoints.contains(where: { $0.serviceName == service.name }) {
                savedEndpoints[index].serviceName = service.name
                persistEndpoints()
            }
            // Keep saved entries pointing at the phone's current port.
            if let index = savedEndpoints.firstIndex(where: { $0.serviceName == service.name }),
               savedEndpoints[index].host != service.host || savedEndpoints[index].port != service.port {
                savedEndpoints[index].host = service.host
                savedEndpoints[index].port = service.port
                persistEndpoints()
            }

            guard autoReconnect, !isConnected(service), isKnown(service) else { continue }
            if let last = lastAutoAttempt[service.name], Date().timeIntervalSince(last) < 30 { continue }
            lastAutoAttempt[service.name] = Date()
            log(.app, "Found \(displayName(for: service)) at \(service.address) — reconnecting…")
            do {
                let result = try await connectRecovering(adb, service.address)
                log(.adb, result.combined)
                rememberEndpoint(host: service.host, port: service.port, model: nil, serviceName: service.name)
                await refreshDevices()
            } catch {
                log(.adb, "Auto-reconnect to \(service.address) failed: \(error.localizedDescription)", .warning)
            }
        }
    }

    private var lastServerRestart: Date?

    /// `adb connect`, recovering from a stale adb server that macOS's Local Network
    /// privacy blocks (it fails with "No route to host" even though the phone answers).
    /// The server keeps the permission of whichever app build started it, so after
    /// DroidMirror is rebuilt an old server can lose access.
    private func connectRecovering(_ adb: ADBClient, _ address: String) async throws -> ProcessResult {
        do {
            return try await adb.connect(address)
        } catch {
            guard error.localizedDescription.lowercased().contains("no route to host") else { throw error }
            let (host, port) = SavedEndpoint.split(address)
            guard await Self.canReach(host: host, port: port ?? 5555) else {
                log(.app, "macOS is blocking DroidMirror from your local network. Turn DroidMirror on in System Settings → Privacy & Security → Local Network.", .hint)
                throw error
            }
            let recentlyRestarted = lastServerRestart.map { Date().timeIntervalSince($0) < 60 } ?? false
            guard !isMirroring, !recentlyRestarted else { throw error }
            lastServerRestart = Date()
            log(.app, "The phone answers, but adb's background server is blocked by macOS. Restarting it from DroidMirror…", .warning)
            _ = try? await adb.run(["kill-server"], timeout: 10)
            _ = try? await adb.run(["start-server"], timeout: 20)
            return try await adb.connect(address)
        }
    }

    /// TCP reachability test from DroidMirror's own process (which has the Local Network permission).
    private static func canReach(host: String, port: Int) async -> Bool {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return false }
        return await withCheckedContinuation { continuation in
            let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
            let finished = AtomicFlag()
            let finish: (Bool) -> Void = { reachable in
                guard finished.trySet() else { return }
                connection.cancel()
                continuation.resume(returning: reachable)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(true)
                case .failed, .waiting: finish(false)
                default: break
                }
            }
            connection.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { finish(false) }
        }
    }

    /// A phone we've connected to before: matched by its mDNS name, or by IP for older entries.
    private func isKnown(_ service: DiscoveredService) -> Bool {
        savedEndpoints.contains { endpoint in
            if let name = endpoint.serviceName { return name == service.name }
            return endpoint.host == service.host && endpoint.port != nil
        }
    }

    /// Connects to a phone found on the network.
    func connect(to service: DiscoveredService) {
        connect(to: service.address)
    }

    // MARK: - Device polling

    func startPolling() {
        pollTask?.cancel()
        bonjour.onChange = { [weak self] services in
            guard let self else { return }
            self.bonjourServices = services
            // React straight away: a phone that reappears reconnects within a second or two.
            Task { await self.refreshDiscovery() }
        }
        bonjour.start()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refreshDevices()
                self.pollCount += 1
                if self.pollCount % 2 == 1 { await self.refreshDiscovery() }
                if self.pollCount % 15 == 0 { self.bonjour.refresh() }
                // Poll every 2 s while idle; back off while mirroring.
                let seconds: UInt64 = self.status == .disconnected ? 2 : 5
                try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            }
        }
    }

    func refreshDevices() async {
        guard let adb else { return }
        do {
            let (found, raw) = try await adb.devices()
            if raw.timedOut { log(.adb, "adb devices timed out.", .warning) }
            if found != devices { devices = found }

            for device in found where !device.isReady && !warnedSerials.contains(device.serial) {
                warnedSerials.insert(device.serial)
                log(.adb, "\(device.serial) is \(device.state.label.lowercased()).", .warning)
                if let hint = LogHints.hint(for: device.state == .unauthorized ? "unauthorized" : "device offline") {
                    log(.app, hint, .hint)
                }
            }
            warnedSerials = warnedSerials.filter { serial in found.contains { $0.serial == serial && !$0.isReady } }

            if selectedDevice == nil || selectedDevice?.isReady == false, !isMirroring {
                if let ready = found.first(where: \.isReady) {
                    selectedSerial = ready.serial
                } else if selectedDevice == nil {
                    selectedSerial = found.first?.serial
                }
            }
        } catch {
            log(.adb, error.localizedDescription, .error)
        }
    }

    // MARK: - Mirroring

    func toggleMirroring() {
        if isMirroring {
            Task { await stopMirroring() }
        } else {
            startMirroring()
        }
    }

    func startMirroring(recording: Bool = false) {
        guard session == nil, !isTransitioning, let scrcpy = scrcpyURL else { return }
        guard let device = selectedDevice else {
            log(.app, "Connect and select a device first.", .warning)
            return
        }
        guard device.isReady else {
            log(.app, "\(displayName(for: device)) is \(device.state.label.lowercased()).", .error)
            if let hint = LogHints.hint(for: device.state == .unauthorized ? "unauthorized" : "device offline") {
                log(.app, hint, .hint)
            }
            return
        }

        let recordURL = recording ? OutputPaths.recordingURL() : nil
        let args = options.arguments(serial: device.serial, windowTitle: displayName(for: device),
                                     recordTo: recordURL, scrcpyMajorVersion: scrcpyMajorVersion)
        let newSession = ScrcpySession(
            executable: scrcpy,
            arguments: args,
            environment: ToolEnvironment.make(adb: adbURL, scrcpy: scrcpy),
            serial: device.serial,
            recordingURL: recordURL
        )
        let sessionID = newSession.id
        newSession.onOutput = { [weak self] line, isError in
            Task { @MainActor in self?.handleScrcpyOutput(line, isError: isError, sessionID: sessionID) }
        }
        newSession.onExit = { [weak self] code in
            Task { @MainActor in self?.handleScrcpyExit(code, sessionID: sessionID) }
        }

        log(.app, "$ \(newSession.commandLine)")
        do {
            try newSession.start()
        } catch {
            log(.scrcpy, "Failed to launch scrcpy: \(error.localizedDescription)", .error)
            return
        }
        session = newSession
        mirroringSerial = device.serial
        isRecording = recording
        status = .connecting
        if let recordURL { log(.app, "Recording to \(recordURL.path)") }

        // Fallback: if scrcpy is still alive after a few seconds, consider it active
        // even if we didn't recognise a "ready" line in its output.
        activationTask?.cancel()
        activationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let self, !Task.isCancelled, self.session?.id == sessionID, self.status == .connecting else { return }
            self.status = .active
        }
    }

    func stopMirroring() async {
        guard let current = session else { return }
        isTransitioning = true
        defer { isTransitioning = false }
        log(.app, "Stopping mirroring…")
        await current.stop()
        // Wait for the exit handler to clear state (it hops through the main actor).
        for _ in 0..<40 where session?.id == current.id {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        if session?.id == current.id { finishSession(current) }
    }

    /// scrcpy can't start/stop recording mid-session, so toggling restarts it.
    func toggleRecording() {
        guard let serial = mirroringSerial, !isTransitioning else { return }
        let startRecording = !isRecording
        Task {
            await stopMirroring()
            selectedSerial = serial
            // Give adb a moment to release the device's scrcpy socket.
            try? await Task.sleep(nanoseconds: 500_000_000)
            startMirroring(recording: startRecording)
        }
    }

    private func handleScrcpyOutput(_ line: String, isError: Bool, sessionID: UUID) {
        let level: LogEntry.Level
        if line.hasPrefix("ERROR") { level = .error }
        else if line.hasPrefix("WARN") { level = .warning }
        else { level = .info }
        log(.scrcpy, line, level)

        if level != .info, let hint = LogHints.hint(for: line) { logHint(hint) }

        if session?.id == sessionID, status == .connecting,
           line.contains("Texture:") || line.contains("Renderer:") || line.contains("Device:") && line.contains("Android") {
            status = .active
        }
    }

    private func handleScrcpyExit(_ code: Int32, sessionID: UUID) {
        guard let current = session, current.id == sessionID else { return }
        if current.stopRequested || code == 0 {
            log(.scrcpy, "scrcpy exited (\(code)).")
        } else {
            log(.scrcpy, "scrcpy exited unexpectedly with code \(code).", .error)
            consoleExpanded = true
        }
        finishSession(current)
    }

    private func finishSession(_ current: ScrcpySession) {
        activationTask?.cancel()
        session = nil
        status = .disconnected
        mirroringSerial = nil
        isRecording = false
        if let url = current.recordingURL, FileManager.default.fileExists(atPath: url.path) {
            log(.app, "Recording saved to \(url.path)")
            NotificationService.post(title: "Recording saved", body: url.lastPathComponent, revealing: url)
        }
    }

    // MARK: - Quick actions

    private var actionSerial: String? { mirroringSerial ?? selectedDevice?.serial }

    func takeScreenshot() {
        guard let adb, let serial = actionSerial else { return }
        Task {
            do {
                let png = try await adb.screenshot(serial: serial)
                let url = OutputPaths.screenshotURL()
                try png.write(to: url)
                log(.app, "Screenshot saved to \(url.path)")
                NotificationService.post(title: "Screenshot saved", body: url.lastPathComponent, revealing: url)
            } catch {
                log(.adb, "Screenshot failed: \(error.localizedDescription)", .error)
            }
        }
    }

    func send(_ key: AndroidKey) {
        guard let adb, let serial = actionSerial else { return }
        Task {
            do {
                let result = try await adb.keyEvent(serial: serial, key: key)
                if !result.succeeded { log(.adb, "\(key.label) failed: \(result.combined)", .error) }
            } catch {
                log(.adb, "\(key.label) failed: \(error.localizedDescription)", .error)
            }
        }
    }

    // MARK: - Wireless

    /// USB → Wi-Fi: find IP, `adb tcpip 5555`, then `adb connect IP:5555`.
    func switchSelectedDeviceToWiFi() {
        guard let adb, let device = selectedDevice, device.isReady, device.connectionType == .usb else { return }
        let name = displayName(for: device)
        Task {
            wirelessActivity = "Finding \(name)'s IP address…"
            defer { wirelessActivity = nil }
            do {
                let ip = try await adb.wifiIPAddress(serial: device.serial)
                log(.adb, "\(name) Wi-Fi address: \(ip)")

                wirelessActivity = "Enabling wireless adb on port 5555…"
                let tcp = try await adb.enableTCPIP(serial: device.serial)
                log(.adb, tcp.combined)

                let address = "\(ip):5555"
                wirelessActivity = "Connecting to \(address)…"
                var lastError: Error?
                for attempt in 1...4 {
                    // adbd restarts after `tcpip`; give it time before connecting.
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 800_000_000)
                    do {
                        let result = try await connectRecovering(adb, address)
                        log(.adb, result.combined)
                        rememberEndpoint(host: ip, port: 5555, model: device.friendlyModel)
                        if let nickname = nicknames[device.serial] { setNickname(nickname, for: address) }
                        await refreshDevices()
                        if !isMirroring { selectedSerial = address }
                        log(.app, "\(name) is connected over Wi-Fi — you can unplug the USB cable.")
                        return
                    } catch {
                        lastError = error
                    }
                }
                throw lastError ?? ADBError.commandFailed("adb connect \(address) failed")
            } catch {
                log(.adb, "Switch to Wi-Fi failed: \(error.localizedDescription)", .error)
                if let hint = LogHints.hint(for: error.localizedDescription) { logHint(hint) }
            }
        }
    }

    func connect(to rawAddress: String) {
        guard let adb else { return }
        let address = rawAddress.trimmingCharacters(in: .whitespaces)
        guard !address.isEmpty else { return }
        let (host, port) = SavedEndpoint.split(address)
        let target = port == nil ? "\(host):5555" : address
        Task {
            wirelessActivity = "Connecting to \(target)…"
            defer { wirelessActivity = nil }
            do {
                let result = try await connectRecovering(adb, target)
                log(.adb, result.combined)
                await refreshDevices()
                let model = devices.first { $0.serial == target }?.friendlyModel
                let service = discoveredServices.first { $0.kind == .connect && $0.address == target }
                rememberEndpoint(host: host, port: port ?? 5555, model: model, serviceName: service?.name)
                if !isMirroring, devices.contains(where: { $0.serial == target }) { selectedSerial = target }
            } catch {
                log(.adb, error.localizedDescription, .error)
                if let hint = LogHints.hint(for: error.localizedDescription) { logHint(hint) }
            }
        }
    }

    func pair(address rawAddress: String, code rawCode: String) {
        guard let adb else { return }
        let address = rawAddress.trimmingCharacters(in: .whitespaces)
        let code = rawCode.trimmingCharacters(in: .whitespaces)
        guard !address.isEmpty, !code.isEmpty else { return }
        Task {
            wirelessActivity = "Pairing with \(address)…"
            defer { wirelessActivity = nil }
            do {
                let result = try await adb.pair(address, code: code)
                log(.adb, result.combined)
                let host = SavedEndpoint.split(address).host
                rememberEndpoint(host: host, port: nil, model: nil)
                log(.app, "Paired. Now connect using the IP address & port shown under “Wireless debugging” (not the pairing port).", .hint)
                await refreshDevices()
            } catch {
                log(.adb, error.localizedDescription, .error)
                logHint(LogHints.hint(for: "failed to pair") ?? "")
            }
        }
    }

    func disconnect(_ device: AndroidDevice) {
        guard let adb, device.connectionType == .wifi else { return }
        Task {
            if mirroringSerial == device.serial { await stopMirroring() }
            let result = try? await adb.disconnect(device.serial)
            log(.adb, result?.combined ?? "Disconnected \(device.serial)")
            await refreshDevices()
        }
    }

    // MARK: - Persistence

    func requestRename(_ device: AndroidDevice) {
        renameTarget = RenameTarget(key: nicknameKey(for: device), defaultName: device.friendlyModel,
                                    currentName: displayName(for: device))
    }

    func requestRename(_ endpoint: SavedEndpoint) {
        guard let address = endpoint.address else { return }
        let key = endpoint.serviceName.flatMap(DiscoveredService.hardwareSerial(fromServiceName:)) ?? address
        renameTarget = RenameTarget(key: key, defaultName: endpoint.modelName ?? endpoint.host,
                                    currentName: displayName(for: endpoint))
    }

    func setNickname(_ nickname: String, for serial: String) {
        let trimmed = nickname.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { nicknames.removeValue(forKey: serial) } else { nicknames[serial] = trimmed }
        defaults.set(nicknames, forKey: Keys.nicknames)
    }

    private func rememberEndpoint(host: String, port: Int?, model: String?, serviceName: String? = nil) {
        var entry = savedEndpoints.first { $0.host == host }
            ?? SavedEndpoint(host: host, port: nil, modelName: nil, serviceName: nil, lastUsed: Date())
        if let port { entry.port = port }
        if let model { entry.modelName = model }
        if let serviceName { entry.serviceName = serviceName }
        entry.lastUsed = Date()
        savedEndpoints.removeAll { $0.host == host }
        savedEndpoints.insert(entry, at: 0)
        persistEndpoints()
    }

    func forgetEndpoint(_ endpoint: SavedEndpoint) {
        savedEndpoints.removeAll { $0.id == endpoint.id }
        persistEndpoints()
    }

    private func persistEndpoints() {
        if let data = try? JSONEncoder().encode(savedEndpoints) { defaults.set(data, forKey: Keys.endpoints) }
    }

    // MARK: - Logging

    func log(_ source: LogEntry.Source, _ message: String, _ level: LogEntry.Level = .info) {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        logs.append(LogEntry(source: source, level: level, message: text))
        if logs.count > maxLogEntries { logs.removeFirst(logs.count - maxLogEntries) }
        if level == .error { consoleExpanded = true }
    }

    private func logHint(_ hint: String) {
        guard !hint.isEmpty else { return }
        if let last = lastHint, last.text == hint, Date().timeIntervalSince(last.date) < 10 { return }
        lastHint = (hint, Date())
        log(.app, hint, .hint)
    }

    func clearLogs() { logs.removeAll() }

    func copyLogs() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logs.map(\.plainText).joined(separator: "\n"), forType: .string)
    }

    // MARK: - Lifecycle

    /// Called from applicationWillTerminate: kill scrcpy synchronously so it never outlives us.
    func shutdown() {
        pollTask?.cancel()
        bonjour.stop()
        activationTask?.cancel()
        session?.stopSynchronously()
        session = nil
    }
}
