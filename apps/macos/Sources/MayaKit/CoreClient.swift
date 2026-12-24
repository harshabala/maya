import Foundation

public enum CoreIpcState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case error(String)
}

public enum CoreStorage: Sendable {
    /// Production: `~/Library/Application Support/Maya/maya.sqlite`
    case persistent
    /// Explicit test/simulator only.
    case memory
}

public struct CoreError: Error, LocalizedError, Equatable {
    public var code: Int
    public var message: String
    public var errorDescription: String? { message }
}

// MARK: - Typed results (mirror maya-rpc; snake_case on the wire)

public struct HelloResult: Decodable, Equatable, Sendable {
    public var product: String
    public var coreVersion: String
    public var protocolVersion: String
    public var writeCapable: Bool
}

public struct CaptureStatus: Decodable, Equatable, Sendable {
    public var active: Bool
    public var mode: String
    public var sourceKind: String?
    public var sessionId: String?
    public var frameCount: UInt64
    public var transmitting: Bool
    public var listenOnly: Bool
    public var logSha256: String?
}

public struct FrameView: Decodable, Equatable, Sendable {
    public var timestampNs: UInt64
    public var arbitrationId: String
    public var dlc: UInt8
    public var dataHex: String
    public var direction: String
}

public struct SessionSummary: Decodable, Equatable, Identifiable, Sendable {
    public var id: String
    public var vehicleId: String
    public var startedAt: String
    public var sourceKind: String
    public var frameCount: UInt64
    public var listenOnly: Bool
    public var transmitting: Bool
    public var rawLogPath: String?
    public var rawLogSha256: String?
    /// Bitrate stored with the session, in bit/s. Absent when the core did not record one.
    public var bitrate: Int64?
}

/// One controller from `vehicle.get_module_map`. Identity only: no part number,
/// coding string, or fault state is included because this phase does not read them.
public struct ProfileModule: Decodable, Equatable, Identifiable, Sendable {
    public var logicalAddress: String
    public var role: String
    public var source: String

    public var id: String { logicalAddress }
}

/// `vehicle.get_profile`. `nickname` is the only required field.
public struct VehicleRecord: Decodable, Equatable, Sendable {
    public var nickname: String
    public var make: String?
    public var model: String?
    public var generation: String?
    public var modelYear: Int?
    public var engine: String?
    public var transmission: String?
    public var platform: String?
    public var profileKind: String?

    public init(
        nickname: String,
        make: String? = nil,
        model: String? = nil,
        generation: String? = nil,
        modelYear: Int? = nil,
        engine: String? = nil,
        transmission: String? = nil,
        platform: String? = nil,
        profileKind: String? = nil
    ) {
        self.nickname = nickname
        self.make = make
        self.model = model
        self.generation = generation
        self.modelYear = modelYear
        self.engine = engine
        self.transmission = transmission
        self.platform = platform
        self.profileKind = profileKind
    }
}

/// Offline profile module list. `authoritative` is false until a live gateway list is read.
public struct ModuleMap: Decodable, Equatable, Sendable {
    public var authoritative: Bool
    public var vehicleId: String
    public var profileKind: String
    public var source: String
    public var modules: [ProfileModule]
    public var note: String?
}

/// Local stdio JSON-RPC to `maya-daemon --stdio`. No TCP, no Network.framework.
/// Calls are serialised by `lock`, so one client may be used from any thread.
public final class CoreClient: @unchecked Sendable {
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var stdoutBuffer = Data()
    private var nextId: Int = 1
    private let lock = NSLock()
    private var _state: CoreIpcState = .disconnected

    public init() {}

    public var state: CoreIpcState {
        lock.lock()
        defer { lock.unlock() }
        return _state
    }

    public func startDaemon(
        binary: URL,
        extraEnvironment: [String: String] = [:],
        storage: CoreStorage = .persistent
    ) throws {
        stop()
        lock.lock()
        defer { lock.unlock() }
        _state = .connecting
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
        // Never an undrained Pipe: the daemon would block once ~64 KiB of logs pile up.
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            _state = .error(error.localizedDescription)
            throw error
        }
        process = proc
        stdinHandle = input.fileHandleForWriting
        stdoutHandle = output.fileHandleForReading
        stdoutBuffer.removeAll(keepingCapacity: true)
        _state = .connected
    }

    /// Raw call: returns the whole response object (`result` or `error`).
    public func call(method: String, params: [String: Any] = [:]) throws -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        guard _state == .connected, let stdinHandle, let stdoutHandle else {
            throw CoreError(code: -1, message: "maya-core is disconnected")
        }
        nextId += 1
        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": nextId,
            "method": method,
            "params": params,
        ]
        var line = try JSONSerialization.data(withJSONObject: body)
        line.append(0x0A)
        do {
            try stdinHandle.write(contentsOf: line)
        } catch {
            _state = .error("core closed the pipe")
            throw CoreError(code: -2, message: "maya-core disconnected")
        }
        guard let responseLine = readLine(from: stdoutHandle) else {
            _state = .error("core closed the pipe")
            throw CoreError(code: -2, message: "maya-core disconnected")
        }
        let obj = try JSONSerialization.jsonObject(with: responseLine) as? [String: Any]
        return obj ?? [:]
    }

    /// Typed call: decodes `result` into `T`, or throws the RPC error.
    public func call<T: Decodable>(_ method: String, params: [String: Any] = [:], as _: T.Type = T.self) throws -> T {
        let response = try call(method: method, params: params)
        if let err = response["error"] as? [String: Any] {
            throw CoreError(code: err["code"] as? Int ?? 0, message: err["message"] as? String ?? "error")
        }
        let result = response["result"] ?? [String: Any]()
        let data = try JSONSerialization.data(withJSONObject: result)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    public func hello() throws -> HelloResult { try call("core.hello") }

    public func listFixtures() throws -> [String] {
        struct R: Decodable { var fixtures: [String] }
        return try call("replay.list_fixtures", as: R.self).fixtures
    }

    public func replayLoad(path: String) throws -> CaptureStatus {
        try call("replay.load", params: ["source": "replay", "path": path])
    }

    public func frames(limit: Int) throws -> [FrameView] {
        struct R: Decodable { var frames: [FrameView] }
        return try call("capture.frames", params: ["limit": limit], as: R.self).frames
    }

    public func sessions() throws -> [SessionSummary] {
        struct R: Decodable { var sessions: [SessionSummary] }
        return try call("session.list", as: R.self).sessions
    }

    /// Profile module list from `vehicle.get_module_map`.
    public func moduleMap() throws -> ModuleMap {
        try call("vehicle.get_module_map")
    }

    /// Selected vehicle from `vehicle.get_profile`. Fields other than `nickname` may be null.
    public func vehicleProfile() throws -> VehicleRecord {
        try call("vehicle.get_profile")
    }

    /// Ask the core to exit, then drop the pipes. Closing stdin also ends the daemon.
    public func shutdown() {
        _ = try? call(method: "core.shutdown")
        stop()
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        try? stdinHandle?.close()
        stdinHandle = nil
        stdoutHandle = nil
        stdoutBuffer.removeAll()
        if let process, process.isRunning {
            process.terminate()
        }
        process = nil
        _state = .disconnected
    }

    deinit {
        if let process, process.isRunning {
            process.terminate()
        }
    }

    /// Buffered newline-delimited reader. Same framing as `maya_rpc::LineBuffer`.
    private func readLine(from handle: FileHandle) -> Data? {
        while true {
            if let idx = stdoutBuffer.firstIndex(of: 0x0A) {
                var lineData = stdoutBuffer.subdata(in: stdoutBuffer.startIndex..<idx)
                stdoutBuffer.removeSubrange(stdoutBuffer.startIndex...idx)
                if lineData.last == 0x0D { lineData.removeLast() }
                if !lineData.isEmpty { return lineData }
                continue
            }
            // `availableData` returns as soon as any bytes arrive. `readData(ofLength:)`
            // would block on a pipe until the full length or EOF, hanging every call.
            let chunk = handle.availableData
            if chunk.isEmpty {
                return nil
            }
            stdoutBuffer.append(chunk)
        }
    }
}
