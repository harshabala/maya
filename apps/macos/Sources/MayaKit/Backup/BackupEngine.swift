import Foundation

/// A recording from the car, as the core lists it.
public struct Recording: Equatable, Sendable {
    public var id: String
    public var file: URL
}

/// Moves recordings to Drive and back, one at a time.
///
/// The order is the safety: lock, prove it opens again, upload, have Google say what it holds,
/// and only then remove the copy on this Mac.
public actor BackupEngine {
    public struct Entry: Codable, Equatable, Sendable {
        /// Of the recording itself, and of the locked file Drive holds.
        var plain: String?, locked: String
        var size: Int
        var upload: URL?
        var driveID: String?
        public var original: String?
        public var onThisMac = true
        /// Brought back by the owner, so it is not removed again.
        var keep = false
        public var inDrive: Bool { driveID != nil }
    }

    private let folder: URL
    private let drive: DriveClient
    private let cipher: RecordingCipher
    private let pause: @Sendable (Int) async throws -> Void
    private let files = FileManager.default
    public private(set) var ledger: [String: Entry] = [:]

    public init(
        folder: URL, drive: DriveClient, key: Data,
        pause: @escaping @Sendable (Int) async throws -> Void = { try await Task.sleep(for: .seconds(1 << $0)) }
    ) throws {
        self.folder = folder
        self.drive = drive
        self.pause = pause
        cipher = RecordingCipher(key: key)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let list = folder.appendingPathComponent("ledger.json")
        if FileManager.default.fileExists(atPath: list.path) {
            ledger = try JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: list))
        }
    }

    public func upload(_ recording: Recording) async throws {
        let id = recording.id
        if ledger[id]?.inDrive == true { return }
        let staged = folder.appendingPathComponent(id + ".maya")
        if ledger[id] == nil || !files.fileExists(atPath: staged.path) {
            ledger[id] = try lock(recording, to: staged)
            try save()
        }
        guard let entry = ledger[id] else { return }
        // An earlier run may have finished the upload and stopped before writing it down.
        var found = try await drive.files(named: staged.lastPathComponent).first { $0.holds(sha256: entry.locked, size: entry.size) }
        if found == nil { found = try await drive.file(send(staged, id)) }
        guard let found, found.holds(sha256: entry.locked, size: entry.size) else {
            // Start clean next time.
            ledger[id] = nil
            try save()
            try? files.removeItem(at: staged)
            throw BackupFailure.changedInTransit
        }
        ledger[id]?.driveID = found.id
        ledger[id]?.upload = nil
        try save()
        try? files.removeItem(at: staged)
    }

    /// Removes the copy on this Mac, if Google holds the same bytes today and the file here is
    /// still the one that was uploaded.
    public func free(_ recording: Recording) async throws {
        guard let entry = ledger[recording.id], let driveID = entry.driveID, let plain = entry.plain, !entry.keep,
              files.fileExists(atPath: recording.file.path) else { return }
        var held: DriveFile?
        do { held = try await drive.file(driveID) } catch BackupFailure.missingInDrive {}
        guard held?.holds(sha256: entry.locked, size: entry.size) == true, try RecordingCipher.sha256(of: recording.file) == plain else {
            // Gone from Drive, or changed here: it is uploaded afresh next time.
            ledger[recording.id] = nil
            try save()
            return
        }
        ledger[recording.id]?.original = recording.file.path
        ledger[recording.id]?.onThisMac = false
        try save()
        try files.removeItem(at: recording.file)
    }

    public func bringBack(_ id: String) async throws {
        guard let entry = ledger[id], let driveID = entry.driveID, !entry.onThisMac, let original = entry.original else { return }
        let locked = folder.appendingPathComponent(id + ".back")
        defer { try? files.removeItem(at: locked) }
        try await drive.download(drive.file(driveID), to: locked)
        guard try RecordingCipher.sha256(of: locked) == entry.locked else { throw BackupFailure.changedInTransit }
        try cipher.open(locked, to: URL(fileURLWithPath: original), id: id)
        ledger[id]?.onThisMac = true
        ledger[id]?.keep = true
        try save()
    }

    /// Sends a small made-up file all the way there and back, then removes it from Drive.
    public func tryOut() async throws {
        let id = "test-" + UUID().uuidString.lowercased()
        let paths = ["plain", "locked", "back", "opened"].map { folder.appendingPathComponent("\(id).\($0)") }
        defer { for path in paths { try? files.removeItem(at: path) } }
        try Data((0..<300_000).map { _ in UInt8.random(in: .min ... .max) }).write(to: paths[0])
        try cipher.seal(paths[0], to: paths[1], id: id)
        let made = try await drive.file(send(paths[1], id))
        do {
            try await drive.download(made, to: paths[2])
            try cipher.open(paths[2], to: paths[3], id: id)
            guard try RecordingCipher.sha256(of: paths[0]) == RecordingCipher.sha256(of: paths[3]) else { throw BackupFailure.changedInTransit }
        } catch {
            try? await drive.delete(made.id)
            throw error
        }
        try await drive.delete(made.id)
    }

    private func lock(_ recording: Recording, to staged: URL) throws -> Entry {
        let plain = try RecordingCipher.sha256(of: recording.file)
        try cipher.seal(recording.file, to: staged, id: recording.id)
        let proof = folder.appendingPathComponent(recording.id + ".proof")
        defer { try? files.removeItem(at: proof) }
        try cipher.open(staged, to: proof, id: recording.id)
        guard try RecordingCipher.sha256(of: proof) == plain else { throw BackupFailure.changedInTransit }
        let size = try files.attributesOfItem(atPath: staged.path)[.size] as? Int ?? 0
        return Entry(plain: plain, locked: try RecordingCipher.sha256(of: staged), size: size)
    }

    /// Sends what Google doesn't have yet, picking up where an earlier try stopped.
    private func send(_ staged: URL, _ id: String) async throws -> String {
        let size = try files.attributesOfItem(atPath: staged.path)[.size] as? Int ?? 0
        let input = try FileHandle(forReadingFrom: staged)
        defer { try? input.close() }
        var place = ledger[id]?.upload, step = DriveClient.Progress.expired, tries = 0
        if let place { step = try await drive.progress(place, size: size) }
        while true {
            switch step {
            case .done(let file): return file.id
            case .expired:
                place = try await drive.begin(id + ".maya", size: size)
                if ledger[id] != nil {
                    ledger[id]?.upload = place
                    try save()
                }
                step = .at(0)
            case .at(let offset):
                try Task.checkCancellation()
                guard let place else { step = .expired; continue }
                try input.seek(toOffset: UInt64(offset))
                let data = try input.read(upToCount: drive.piece) ?? Data()
                do {
                    let next = try await drive.send(data, at: offset, of: size, to: place)
                    if next == step { throw URLError(.cannotWriteToFile) }
                    step = next
                    tries = 0
                } catch where Self.passing(error) && tries < 5 {
                    try await pause(tries)
                    tries += 1
                    step = (try? await drive.progress(place, size: size)) ?? step
                }
            }
        }
    }

    private static func passing(_ error: Error) -> Bool {
        if let error = error as? URLError { return error.code != .cancelled }
        if case .refused(let code) = error as? BackupFailure { return code == 429 || code >= 500 }
        return false
    }

    private func save() throws {
        try JSONEncoder().encode(ledger).write(to: folder.appendingPathComponent("ledger.json"), options: .atomic)
    }
}
