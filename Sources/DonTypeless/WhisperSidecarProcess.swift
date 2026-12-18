import Foundation
import OSLog

/// Owns the lifecycle of the bundled faster-whisper (CTranslate2) Python
/// sidecar process. One instance per app run; started lazily on first use of
/// the fast engine, killed when the app terminates.
///
/// The sidecar keeps its model resident in memory across calls, unlike
/// whisper-cli which reloads from disk every invocation -- this is what lets
/// it stay responsive instead of paying a
/// cold-process tax on every dictation.
final class WhisperSidecarProcess: @unchecked Sendable {
    static let shared = WhisperSidecarProcess()

    private let lock = NSLock()
    private var process: Process?
    private var port: Int?
    private let log = Logger(subsystem: "com.donflow.dontypeless", category: "sidecar")

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication_willTerminateNotification,
                                               object: nil, queue: nil) { [weak self] _ in
            self?.stop()
        }
    }

    /// Base URL for the running sidecar, starting it first if needed.
    /// Returns nil if the sidecar's venv/script are missing or it never
    /// becomes healthy in time -- callers should fall back to whisper-cli.
    func ensureRunning() async -> URL? {
        if let port, isAlive() { return URL(string: "http://127.0.0.1:\(port)") }
        guard let pythonPath = Self.venvPythonPath, FileManager.default.isExecutableFile(atPath: pythonPath),
              let scriptPath = Self.sidecarScriptPath, FileManager.default.fileExists(atPath: scriptPath) else {
            log.error("sidecar prerequisites missing (venv or script not found)")
            return nil
        }
        let chosenPort = Self.freePort() ?? 8756
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonPath)
        process.arguments = [scriptPath, String(chosenPort)]
        process.standardOutput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            log.error("could not launch sidecar: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        setRunning(process: process, port: chosenPort)
        log.info("sidecar starting on port \(chosenPort, privacy: .public), pid=\(process.processIdentifier, privacy: .public)")

        let url = URL(string: "http://127.0.0.1:\(chosenPort)")!
        // Model load can take several seconds on first use; poll rather than
        // guessing a fixed sleep.
        for _ in 0..<40 {
            if await Self.isHealthy(url) { return url }
            try? await Task.sleep(for: .milliseconds(250))
        }
        log.error("sidecar did not become healthy in time")
        return nil
    }

    func stop() {
        lock.lock()
        let process = process
        self.process = nil
        self.port = nil
        lock.unlock()
        if process?.isRunning == true { process?.terminate() }
    }

    private func setRunning(process: Process, port: Int) {
        lock.lock()
        self.process = process
        self.port = port
        lock.unlock()
    }

    private func isAlive() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return process?.isRunning == true
    }

    private static func isHealthy(_ base: URL) async -> Bool {
        var request = URLRequest(url: base.appendingPathComponent("health"))
        request.timeoutInterval = 1
        return (try? await URLSession.shared.data(for: request)) != nil
    }

    private static func freePort() -> Int? {
        // Let the OS assign one by binding to port 0, then read it back.
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        guard socketFD >= 0 else { return nil }
        defer { close(socketFD) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &addr) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else { return nil }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let got = withUnsafeMutablePointer(to: &addr) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(socketFD, $0, &length)
            }
        }
        guard got == 0 else { return nil }
        return Int(UInt16(bigEndian: addr.sin_port))
    }

    static var venvPythonPath: String? {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let path = support.appendingPathComponent("DonTypeless/pyserver/venv/bin/python3").path
        return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }

    static var sidecarScriptPath: String? {
        if let bundled = Bundle.main.path(forResource: "whisper_sidecar", ofType: "py") { return bundled }
        // Development (swift run/swift test) fallback: the script lives in
        // the repo's Resources/ directory, not inside a built .app bundle.
        let devPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/whisper_sidecar.py").path
        return FileManager.default.fileExists(atPath: devPath) ? devPath : nil
    }
}

// Avoids importing AppKit's NSApplication type into this file just for one
// notification name constant.
private let NSApplication_willTerminateNotification = Notification.Name("NSApplicationWillTerminateNotification")
