import CryptoKit
import Foundation
@testable import MayaKit
import Testing

/// Answers as Google would, from memory. Can drop the line, lie about a checksum, or sign the owner out.
private actor FakeGoogle: WebTransport {
    struct Stored { var name: String; var data: Data; var folder = false }
    var stored: [String: Stored] = [:]
    var uploads: [String: (name: String, size: Int, data: Data)] = [:]
    var dropAfterPieces: Int?
    var liesAboutChecksum = false
    var staleTokens: Set<String> = []
    var tokensGiven = 0, piecesReceived = 0
    var sent: [URLRequest] = []

    func set(dropAfterPieces n: Int?) { dropAfterPieces = n }
    func set(lies: Bool) { liesAboutChecksum = lies }
    func expireToken() { staleTokens.insert("access-\(tokensGiven)") }
    func remove(_ name: String) { stored = stored.filter { $0.value.name != name } }
    var recordings: [Stored] { stored.values.filter { !$0.folder } }

    private func reply(_ request: URLRequest, _ code: Int, _ body: Any? = nil, _ headers: [String: String] = [:]) -> (Data, HTTPURLResponse) {
        let data = (body as? Data) ?? body.map { try! JSONSerialization.data(withJSONObject: $0) } ?? Data()
        return (data, HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: headers)!)
    }

    private func describe(_ id: String) -> [String: Any] {
        let file = stored[id]!
        let sum = SHA256.hash(data: liesAboutChecksum ? Data([1]) : file.data).map { String(format: "%02x", $0) }.joined()
        return ["id": id, "name": file.name, "size": String(file.data.count), "sha256Checksum": sum, "trashed": false]
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        sent.append(request)
        let url = request.url!, path = url.path
        let query = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        if path == "/token" {
            let body = String(decoding: request.httpBody!, as: UTF8.self)
            tokensGiven += 1
            var answer: [String: Any] = ["access_token": "access-\(tokensGiven)", "expires_in": 3600, "scope": GoogleSession.scope]
            if body.contains("authorization_code") { answer["refresh_token"] = "refresh/1" }
            return reply(request, 200, answer)
        }
        if path == "/revoke" { return reply(request, 200) }
        if let id = query["upload_id"] {
            guard var upload = uploads[id] else { return reply(request, 404) }
            let range = request.value(forHTTPHeaderField: "Content-Range")!
            if !range.contains("*") {
                if let left = dropAfterPieces {
                    if left == 0 { throw URLError(.networkConnectionLost) }
                    dropAfterPieces = left - 1
                }
                #expect(range.hasPrefix("bytes \(upload.data.count)-"), "pieces arrive in order: \(range)")
                upload.data += request.httpBody!
                piecesReceived += 1
                uploads[id] = upload
            }
            if upload.data.count == upload.size {
                if stored[id] == nil { stored[id] = Stored(name: upload.name, data: upload.data) }
                return reply(request, 200, ["id": id])
            }
            return reply(request, 308, nil, upload.data.isEmpty ? [:] : ["Range": "bytes=0-\(upload.data.count - 1)"])
        }
        let token = request.value(forHTTPHeaderField: "Authorization")?.replacingOccurrences(of: "Bearer ", with: "") ?? ""
        if token.isEmpty || staleTokens.contains(token) { return reply(request, 401) }
        if path == "/drive/v3/about" { return reply(request, 200, ["user": ["emailAddress": "someone@example.com"]]) }
        if path == "/upload/drive/v3/files" {
            let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            let id = "file-\(uploads.count)"
            uploads[id] = (body["name"] as! String, Int(request.value(forHTTPHeaderField: "X-Upload-Content-Length")!)!, Data())
            return reply(request, 200, nil, ["Location": "https://www.googleapis.com/upload/drive/v3/files?upload_id=\(id)"])
        }
        if path == "/drive/v3/files" {
            if request.httpMethod == "POST" {
                stored["folder"] = Stored(name: "Maya", data: Data(), folder: true)
                return reply(request, 200, ["id": "folder"])
            }
            let wantsFolder = query["q"]!.contains("mimeType")
            let found = stored.filter { $0.value.folder == wantsFolder && (wantsFolder || !query["q"]!.contains("name") || query["q"]!.contains("'\($0.value.name)'")) }
            return reply(request, 200, ["files": found.keys.map(describe)])
        }
        let id = url.lastPathComponent
        guard let file = stored[id] else { return reply(request, 404) }
        if request.httpMethod == "DELETE" { stored[id] = nil; return reply(request, 204) }
        if query["alt"] == "media" {
            let ends = request.value(forHTTPHeaderField: "Range")!.dropFirst(6).split(separator: "-").map { Int($0)! }
            return reply(request, 206, Data(file.data[ends[0]...ends[1]]))
        }
        return reply(request, 200, describe(id))
    }
}

private final class MemorySecrets: SecretStore, @unchecked Sendable {
    private var values: [String: Data] = [:]
    private let lock = NSLock()
    func read(_ name: String) -> Data? { lock.withLock { values[name] } }
    func write(_ name: String, _ value: Data?) { lock.withLock { values[name] = value } }
}

private let client = "123-abc.apps.googleusercontent.com"

private struct Bench {
    let google = FakeGoogle(), secrets = MemorySecrets(), key = RecoveryKey.make()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("maya-backup-" + UUID().uuidString)
    let recording: Recording
    let content: Data

    init(bytes: Int = 1000) throws {
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("logs"), withIntermediateDirectories: true)
        content = Data((0..<bytes).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        recording = Recording(id: "r1", file: folder.appendingPathComponent("logs/r1.jsonl.zst"))
        try content.write(to: recording.file)
        secrets.write(GoogleSession.refreshName, Data("refresh/1".utf8))
    }

    func engine(key other: Data? = nil) throws -> BackupEngine {
        let session = GoogleSession(clientID: client, secrets: secrets, web: google)
        let drive = DriveClient(session: session, web: google, piece: 300, pause: { _ in })
        return try BackupEngine(folder: folder.appendingPathComponent("backup"), drive: drive, key: other ?? key, pause: { _ in })
    }

    var isHere: Bool { FileManager.default.fileExists(atPath: recording.file.path) }
    var leftovers: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("backup").path)) ?? []).filter { $0 != "ledger.json" }
    }
    func clean() { try? FileManager.default.removeItem(at: folder) }
}

@Test func aLockedRecordingOpensOnlyWholeWithItsOwnKeyAndName() throws {
    let bench = try Bench()
    defer { bench.clean() }
    let locked = bench.folder.appendingPathComponent("locked"), opened = bench.folder.appendingPathComponent("opened")
    let cipher = RecordingCipher(key: bench.key, piece: 100)
    // Empty, shorter than, equal to and across the piece size.
    for size in [0, 1, 99, 100, 101, 200, 950] {
        let plain = Data(bench.content.prefix(size))
        try plain.write(to: opened)
        try cipher.seal(opened, to: locked, id: "a")
        try cipher.open(locked, to: opened, id: "a")
        #expect(try Data(contentsOf: opened) == plain, "\(size) bytes")
    }
    let whole = try Data(contentsOf: locked)
    #expect(whole.range(of: bench.content.prefix(20)) == nil)
    let wrong = RecordingCipher.Failure.damagedOrWrongKey
    #expect(throws: wrong) { try cipher.open(locked, to: opened, id: "b") }
    #expect(throws: wrong) { try RecordingCipher(key: RecoveryKey.make(), piece: 100).open(locked, to: opened, id: "a") }
    let head = RecordingCipher.magic.count + RecordingCipher.saltBytes
    // Cut at a piece's end, cut inside one, two pieces swapped, one bit turned.
    var flipped = whole
    flipped[head + 5] ^= 1
    let swapped = whole.prefix(head) + whole[(head + 116)..<(head + 232)] + whole[head..<(head + 116)] + whole.dropFirst(head + 232)
    for bad in [whole.prefix(head + 116), whole.dropLast(3), swapped, flipped] {
        try Data(bad).write(to: locked)
        #expect(throws: wrong) { try cipher.open(locked, to: opened, id: "a") }
    }
}

@Test func theRecoveryKeyCanBeWrittenDownAndTypedBack() throws {
    for _ in 0..<50 {
        let key = RecoveryKey.make(), words = RecoveryKey.words(key)
        #expect(words.split(separator: "-").map(\.count) == Array(repeating: 4, count: 14))
        #expect(RecoveryKey.key(from: words) == key)
        #expect(RecoveryKey.key(from: words.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "0", with: "o")) == key)
        #expect(RecoveryKey.key(from: (words.first == "A" ? "B" : "A") + words.dropFirst()) == nil)
    }
    #expect(RecoveryKey.key(from: "") == nil)
}

@Test func aRecordingGoesUpIsCheckedLeavesThisMacAndComesBack() async throws {
    let bench = try Bench()
    defer { bench.clean() }
    let engine = try bench.engine()
    await bench.google.expireToken()
    try await engine.upload(bench.recording)
    #expect(bench.isHere, "uploading alone removes nothing")
    #expect(bench.leftovers.isEmpty)
    let held = await bench.google.recordings
    #expect(held.map(\.name) == ["r1.maya"])
    #expect(held[0].data.range(of: bench.content.prefix(20)) == nil, "Google only holds the locked file")
    try await engine.free(bench.recording)
    #expect(!bench.isHere)
    // A new launch knows where it went.
    let later = try bench.engine()
    #expect(await later.ledger["r1"]?.onThisMac == false)
    try await later.bringBack("r1")
    #expect(try Data(contentsOf: bench.recording.file) == bench.content)
    try await later.free(bench.recording)
    #expect(bench.isHere, "what the owner brought back stays")
}

@Test func aDroppedLineCarriesOnFromWhereItStopped() async throws {
    let bench = try Bench()
    defer { bench.clean() }
    await bench.google.set(dropAfterPieces: 2)
    await #expect(throws: URLError.self) { try await bench.engine().upload(bench.recording) }
    #expect(bench.isHere)
    await bench.google.set(dropAfterPieces: nil)
    try await bench.engine().upload(bench.recording)
    #expect(await bench.google.recordings.count == 1)
    let size = await bench.google.recordings[0].data.count
    #expect(await bench.google.piecesReceived == (size + 299) / 300, "no piece was sent twice")
}

@Test func nothingLeavesThisMacUnlessGoogleHoldsTheSameBytes() async throws {
    let bench = try Bench()
    defer { bench.clean() }
    let engine = try bench.engine()
    await bench.google.set(lies: true)
    await #expect(throws: BackupFailure.changedInTransit) { try await engine.upload(bench.recording) }
    try await engine.free(bench.recording)
    #expect(bench.isHere)

    await bench.google.set(lies: false)
    try await engine.upload(bench.recording)
    await bench.google.set(lies: true)
    try await engine.free(bench.recording)
    #expect(bench.isHere, "checked again on the day it would be removed")

    await bench.google.set(lies: false)
    try await engine.upload(bench.recording)
    await bench.google.remove("r1.maya")
    try await engine.free(bench.recording)
    #expect(bench.isHere, "the owner deleted it from Drive")

    try await engine.upload(bench.recording)
    try Data("changed".utf8).write(to: bench.recording.file)
    try await engine.free(bench.recording)
    #expect(bench.isHere, "the file here is no longer the one that was uploaded")
}

@Test func theTestFileGoesThereAndBackAndLeavesNothingBehind() async throws {
    let bench = try Bench()
    defer { bench.clean() }
    try await bench.engine().tryOut()
    #expect(await bench.google.recordings.isEmpty)
    #expect(bench.leftovers.isEmpty)
}

@Test func signInAsksOnlyForMayasOwnFilesAndChecksTheAnswer() async throws {
    let request = GoogleSession.request(clientID: client)
    let asked = URLComponents(url: request.url, resolvingAgainstBaseURL: false)!.queryItems!
    let value = { name in asked.first { $0.name == name }?.value }
    #expect(value("scope") == "https://www.googleapis.com/auth/drive.file")
    #expect(value("code_challenge_method") == "S256")
    #expect(value("code_challenge") == Data(SHA256.hash(data: Data(request.verifier.utf8))).urlSafe)
    #expect(request.scheme == "com.googleusercontent.apps.123-abc")
    #expect(!GoogleSession.valid("https://evil.example/") && GoogleSession.valid(client))

    let secrets = MemorySecrets()
    let session = GoogleSession(clientID: client, secrets: secrets, web: FakeGoogle())
    let back = { (query: String) in URL(string: "\(request.scheme):/signed-in?\(query)")! }
    await #expect(throws: BackupFailure.signInAgain) { try await session.finish(request, callback: back("state=other&code=x")) }
    await #expect(throws: BackupFailure.permissionDeclined) { try await session.finish(request, callback: back("state=\(request.state)&error=access_denied")) }
    #expect(secrets.read(GoogleSession.refreshName) == nil)
    try await session.finish(request, callback: back("state=\(request.state)&code=x"))
    #expect(secrets.read(GoogleSession.refreshName) == Data("refresh/1".utf8))
    try await session.signOut()
    #expect(secrets.read(GoogleSession.refreshName) == nil)
}

@MainActor
@Test func nothingIsSentUntilTheOwnerSignsInAndKeepsTheirKey() async throws {
    let bench = try Bench()
    defer { bench.clean() }
    let suite = "maya.tests." + UUID().uuidString
    let settings = try #require(UserDefaults(suiteName: suite))
    defer { settings.removePersistentDomain(forName: suite) }
    let model = BackupModel(settings: settings, secrets: bench.secrets, web: bench.google, dataFolder: bench.folder)
    let row = { (id: String, kind: String, path: String) in
        SessionSummary(id: id, vehicleId: "maya", startedAt: "", sourceKind: kind, frameCount: 1, listenOnly: true, transmitting: false, rawLogPath: path)
    }
    let car = bench.recording.file.path
    let sessions = [
        row("r1", "serial", car), row("r2", "replay", car), row("r3", "simulator", car),
        row("r4", "serial", bench.folder.path + "/logs/../maya.sqlite"), row("r5", "serial", "/etc/hosts"),
    ]
    await model.update(sessions)
    #expect(await bench.google.sent.isEmpty, "off by default")

    model.clientID = client
    await model.signIn { request in URL(string: "\(request.scheme):/signed-in?state=\(request.state)&code=x")! }
    #expect(model.account == "someone@example.com")
    #expect(model.recoveryWords != nil && !model.isOn)
    await model.update(sessions)
    #expect(await bench.google.recordings.isEmpty, "the recovery key comes first")

    await model.keptRecoveryKey()
    #expect(model.problem == nil)
    #expect(await bench.google.recordings.map(\.name) == ["r1.maya"], "only the car's own recording")
    #expect((model.inDrive, model.onlyHere, model.onlyInDrive) == (1, 0, 1))
    #expect(!bench.isHere)
    let words = await bench.google.sent.map { "\($0.url!) \(String(decoding: $0.httpBody ?? Data(), as: UTF8.self))" }.joined()
    #expect(!words.contains("logs/"), "no path on this Mac is sent")

    await model.bringBack()
    #expect(bench.isHere && model.onlyInDrive == 0)
    await model.signOut()
    #expect(!model.isOn)
}
