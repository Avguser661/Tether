import Foundation

struct ProcessResult {
    let status: Int32
    let stdout: Data
    let stderr: Data
    let timedOut: Bool

    var out: String { String(decoding: stdout, as: UTF8.self) }
    var err: String { String(decoding: stderr, as: UTF8.self) }
    /// stdout + stderr, trimmed — adb prints useful text to either.
    var combined: String {
        [out, err].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
    var succeeded: Bool { status == 0 && !timedOut }
}

enum ProcessRunnerError: LocalizedError {
    case launchFailed(String, Error)

    var errorDescription: String? {
        switch self {
        case .launchFailed(let path, let error):
            return "Could not launch \(path): \(error.localizedDescription)"
        }
    }
}

/// Thread-safe byte accumulator for pipe readers.
final class DataBuffer: @unchecked Sendable {
    private var storage = Data()
    private let lock = NSLock()

    func append(_ data: Data) {
        lock.lock(); storage.append(data); lock.unlock()
    }

    var data: Data {
        lock.lock(); defer { lock.unlock() }
        return storage
    }
}

final class AtomicFlag: @unchecked Sendable {
    private var value = false
    private let lock = NSLock()
    func set() { lock.lock(); value = true; lock.unlock() }
    /// Sets the flag and returns true only for the first caller.
    func trySet() -> Bool { lock.lock(); defer { lock.unlock() }; if value { return false }; value = true; return true }
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
}

/// Runs short-lived commands (adb devices, adb shell …) and collects their output.
enum ProcessRunner {
    static func run(
        _ executable: URL,
        _ arguments: [String],
        environment: [String: String]? = nil,
        timeout: TimeInterval = 20
    ) async throws -> ProcessResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            if let environment { process.environment = environment }

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe
            process.standardInput = FileHandle.nullDevice

            let outBuffer = DataBuffer()
            let errBuffer = DataBuffer()
            // Drain pipes continuously: `screencap -p` produces megabytes, which
            // would otherwise fill the 64 KB pipe buffer and deadlock.
            let outDone = drain(outPipe, into: outBuffer)
            let errDone = drain(errPipe, into: errBuffer)
            let timedOut = AtomicFlag()

            process.terminationHandler = { finished in
                DispatchQueue.global(qos: .userInitiated).async {
                    // Wait for EOF on both pipes. If adb forked its background
                    // server it may inherit the pipe and never close it, so cap the wait.
                    _ = outDone.wait(timeout: .now() + 2)
                    _ = errDone.wait(timeout: .now() + 2)
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    errPipe.fileHandleForReading.readabilityHandler = nil
                    continuation.resume(returning: ProcessResult(
                        status: finished.terminationStatus,
                        stdout: outBuffer.data,
                        stderr: errBuffer.data,
                        timedOut: timedOut.isSet
                    ))
                }
            }

            do {
                try process.run()
            } catch {
                outPipe.fileHandleForReading.readabilityHandler = nil
                errPipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(throwing: ProcessRunnerError.launchFailed(executable.path, error))
                return
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak process] in
                guard let process, process.isRunning else { return }
                timedOut.set()
                process.terminate()
            }
        }
    }

    private static func drain(_ pipe: Pipe, into buffer: DataBuffer) -> DispatchSemaphore {
        let eof = DispatchSemaphore(value: 0)
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                eof.signal()
            } else {
                buffer.append(chunk)
            }
        }
        return eof
    }
}
