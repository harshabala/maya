import Foundation

enum CoreIpcState: Equatable {
    case disconnected
    case connecting
    case connected
    case error(String)
}

enum CoreStorage {
    /// Production: `~/Library/Application Support/Maya/maya.sqlite`
    case persistent
    /// Explicit test/simulator only.
    case memory
}

/// Local stdio JSON-RPC to `maya-daemon --stdio`. No TCP, no Network.framework.
final class CoreClient {
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var stdoutBuffer = Data()
    private var nextId: Int = 1
    private let lock = NSLock()
    private let readChunk = 64 * 1024

    var state: CoreIpcState = .disconnected

    func startDaemon(
        binary: URL,
        extraEnvironment: [String: String] = [:],
        storage: CoreStorage = .persistent
    ) throws {
        stop()
        state = .connecting
        let proc = Process()
        proc.executableURL = binary
        var args = ["--stdio"]
        if case .memory = storage {
            args.append("--memory")
        }
        proc.arguments = args
        proc.environment = ProcessInfo.processInfo.environment.merging(extraEnvironment) { _, new in new }
        let input = Pipe()
        let output = Pipe()
        proc.standardInput = input
        proc.standardOutput = output
        proc.standardError = Pipe()
        do {
            try proc.run()
        } catch {
            state = .error(error.localizedDescription)
            throw error
        }
        process = proc
        stdinHandle = input.fileHandleForWriting
        stdoutHandle = output.fileHandleForReading
        stdoutBuffer.removeAll(keepingCapacity: true)
        state = .connected
    }

    func call(method: String, params: [String: Any] = [:]) throws -> [String: Any] {
        guard state == .connected, let stdinHandle, let stdoutHandle else {
            state = .error("disconnected")
            throw NSError(domain: "MayaCore", code: 1, userInfo: [NSLocalizedDescriptionKey: "maya-core is disconnected"])
        }
        lock.lock()
        defer { lock.unlock() }
        nextId += 1
        let id = nextId
        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params,
        ]
        let data = try JSONSerialization.data(withJSONObject: body)
        var line = data
        line.append(0x0A)
        try stdinHandle.write(contentsOf: line)
        guard let responseLine = readLine(from: stdoutHandle) else {
            state = .error("core closed the pipe")
            throw NSError(domain: "MayaCore", code: 2, userInfo: [NSLocalizedDescriptionKey: "maya-core disconnected"])
        }
        let obj = try JSONSerialization.jsonObject(with: Data(responseLine.utf8)) as? [String: Any]
        return obj ?? [:]
    }

    func stop() {
        stdinHandle = nil
        stdoutHandle = nil
        stdoutBuffer.removeAll()
        process?.terminate()
        process = nil
        if state != .disconnected {
            state = .disconnected
        }
    }

    /// Buffered newline-delimited reader. Same framing as `maya_rpc::LineBuffer`.
    private func readLine(from handle: FileHandle) -> String? {
        while true {
            if let idx = stdoutBuffer.firstIndex(of: 0x0A) {
                let lineData = stdoutBuffer.subdata(in: 0..<idx)
                let removeTo = stdoutBuffer.index(after: idx)
                stdoutBuffer.removeSubrange(0..<removeTo)
                if let s = String(data: lineData, encoding: .utf8), !s.isEmpty {
                    return s.hasSuffix("\r") ? String(s.dropLast()) : s
                }
                continue
            }
            let chunk = handle.readData(ofLength: readChunk)
            if chunk.isEmpty {
                return nil
            }
            stdoutBuffer.append(chunk)
        }
    }
}
