import Foundation

/// Owns one long-running `scrcpy` process: streams its output line by line
/// and guarantees it is shut down (SIGINT → SIGTERM → SIGKILL).
final class ScrcpySession {
    let id = UUID()
    let recordingURL: URL?
    let serial: String

    /// Called on a background queue for every output line. `isError` = came from stderr.
    var onOutput: ((String, Bool) -> Void)?
    /// Called on a background queue once the process has exited.
    var onExit: ((Int32) -> Void)?

    private(set) var stopRequested = false
    private let process = Process()
    private let outPipe = Pipe()
    private let errPipe = Pipe()
    private let outLines = LineSplitter()
    private let errLines = LineSplitter()

    init(executable: URL, arguments: [String], environment: [String: String], serial: String, recordingURL: URL?) {
        self.serial = serial
        self.recordingURL = recordingURL
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
    }

    var isRunning: Bool { process.isRunning }
    var commandLine: String {
        ([process.executableURL?.path ?? "scrcpy"] + (process.arguments ?? [])).joined(separator: " ")
    }

    func start() throws {
        attach(outPipe, splitter: outLines, isError: false)
        attach(errPipe, splitter: errLines, isError: true)
        process.terminationHandler = { [weak self] finished in
            guard let self else { return }
            // Give the readers a moment to deliver the last lines.
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
                self.outPipe.fileHandleForReading.readabilityHandler = nil
                self.errPipe.fileHandleForReading.readabilityHandler = nil
                for line in self.outLines.flush() { self.onOutput?(line, false) }
                for line in self.errLines.flush() { self.onOutput?(line, true) }
                self.onExit?(finished.terminationStatus)
            }
        }
        try process.run()
    }

    /// Graceful asynchronous stop. SIGINT lets scrcpy finalize an MP4 recording.
    func stop() async {
        stopRequested = true
        guard process.isRunning else { return }
        process.interrupt()
        if await waitForExit(timeout: 4) { return }
        process.terminate()
        if await waitForExit(timeout: 2) { return }
        kill(process.processIdentifier, SIGKILL)
        _ = await waitForExit(timeout: 1)
    }

    /// Blocking stop for `applicationWillTerminate`, where we cannot await.
    func stopSynchronously(timeout: TimeInterval = 3) {
        stopRequested = true
        guard process.isRunning else { return }
        process.interrupt()
        if blockUntilExit(timeout: timeout) { return }
        process.terminate()
        if blockUntilExit(timeout: 1) { return }
        kill(process.processIdentifier, SIGKILL)
        _ = blockUntilExit(timeout: 0.5)
    }

    private func waitForExit(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return !process.isRunning
    }

    private func blockUntilExit(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { usleep(50_000) }
        return !process.isRunning
    }

    private func attach(_ pipe: Pipe, splitter: LineSplitter, isError: Bool) {
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            for line in splitter.feed(chunk) { self?.onOutput?(line, isError) }
        }
    }
}

/// Splits a byte stream into complete text lines.
final class LineSplitter: @unchecked Sendable {
    private var pending = Data()
    private let lock = NSLock()

    func feed(_ data: Data) -> [String] {
        lock.lock(); defer { lock.unlock() }
        pending.append(data)
        var lines: [String] = []
        while let newline = pending.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let lineData = pending[pending.startIndex..<newline]
            pending.removeSubrange(pending.startIndex...newline)
            let line = String(decoding: lineData, as: UTF8.self).trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { lines.append(line) }
        }
        return lines
    }

    func flush() -> [String] {
        lock.lock(); defer { lock.unlock() }
        let line = String(decoding: pending, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        pending.removeAll()
        return line.isEmpty ? [] : [line]
    }
}
