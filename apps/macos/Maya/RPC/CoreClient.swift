import Foundation

enum CoreIpcState: Equatable {
    case disconnected
    case connecting
    case connected
    case error(String)
}

/// Local stdio JSON-RPC to `maya-daemon --stdio`. No TCP, no Network.framework.
final class CoreClient {
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var nextId: Int = 1
    private let lock = NSLock()

    var state: CoreIpcState = .disconnected

    func startDaemon(binary: URL, extraEnvironment: [String: String] = [:]) throws {
        stop()
        state = .connecting
        let proc = Process()
        proc.executableURL = binary
        proc.arguments = ["--stdio", "--memory"]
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
        process?.terminate()
        process = nil
        if state != .disconnected {
            state = .disconnected
        }
    }

    private func readLine(from handle: FileHandle) -> String? {
        var buf = Data()
        while true {
            let chunk = handle.readData(ofLength: 1)
            if chunk.isEmpty {
                return buf.isEmpty ? nil : String(data: buf, encoding: .utf8)
            }
            if chunk[0] == 0x0A {
                return String(data: buf, encoding: .utf8)
            }
            buf.append(chunk)
        }
    }
}
