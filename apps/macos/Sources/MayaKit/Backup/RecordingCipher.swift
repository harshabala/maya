import CryptoKit
import Foundation

/// Locks a recording before it leaves this Mac, and opens it again.
///
/// Layout: a magic line, a random salt, then sealed pieces (ChaCha20-Poly1305). Each file has its
/// own key, drawn from the owner's key and the salt, so a counter is a safe nonce. The nonce also
/// marks the last piece, so a file cut short does not open, and the recording's id is
/// authenticated, so one file cannot stand in for another.
public struct RecordingCipher: Sendable {
    public enum Failure: Error, Equatable { case notARecording, damagedOrWrongKey }

    static let magic = Data("MAYA-REC-1\n".utf8)
    static let saltBytes = 32
    static let tagBytes = 16
    let piece: Int
    private let master: SymmetricKey

    public init(key: Data, piece: Int = 1 << 20) {
        master = SymmetricKey(data: key)
        self.piece = piece
    }

    public func seal(_ source: URL, to target: URL, id: String) throws {
        let salt = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let key = fileKey(salt)
        try rewrite(source, to: target, reading: piece, skip: 0, header: Self.magic + salt) { data, index, last in
            let box = try ChaChaPoly.seal(data, using: key, nonce: nonce(index, last), authenticating: Data(id.utf8))
            return box.ciphertext + box.tag
        }
    }

    public func open(_ source: URL, to target: URL, id: String) throws {
        let input = try FileHandle(forReadingFrom: source)
        let head = try input.read(upToCount: Self.magic.count + Self.saltBytes) ?? Data()
        try input.close()
        guard head.count == Self.magic.count + Self.saltBytes, head.starts(with: Self.magic) else { throw Failure.notARecording }
        let key = fileKey(Data(head.suffix(Self.saltBytes)))
        do {
            try rewrite(source, to: target, reading: piece + Self.tagBytes, skip: head.count, header: Data()) { data, index, last in
                guard data.count >= Self.tagBytes else { throw Failure.damagedOrWrongKey }
                let box = try ChaChaPoly.SealedBox(
                    nonce: nonce(index, last), ciphertext: data.dropLast(Self.tagBytes), tag: data.suffix(Self.tagBytes)
                )
                return try ChaChaPoly.open(box, using: key, authenticating: Data(id.utf8))
            }
        } catch is CryptoKitError {
            throw Failure.damagedOrWrongKey
        }
    }

    public static func sha256(of file: URL) throws -> String {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        var hash = SHA256()
        while let data = try input.read(upToCount: 1 << 20), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func fileKey(_ salt: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: master, salt: salt, info: Data("maya recording".utf8), outputByteCount: 32)
    }

    private func nonce(_ index: UInt64, _ last: Bool) throws -> ChaChaPoly.Nonce {
        var bytes = Data([0, 0, 0, last ? 1 : 0])
        withUnsafeBytes(of: index.bigEndian) { bytes.append(contentsOf: $0) }
        return try ChaChaPoly.Nonce(data: bytes)
    }

    /// Writes beside the target and moves it into place, so a half-written file never has its name.
    private func rewrite(
        _ source: URL, to target: URL, reading size: Int, skip: Int, header: Data,
        _ change: (Data, UInt64, Bool) throws -> Data
    ) throws {
        let files = FileManager.default
        let draft = target.appendingPathExtension("part")
        guard files.createFile(atPath: draft.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: draft)
            defer { try? output.close() }
            try input.seek(toOffset: UInt64(skip))
            try output.write(contentsOf: header)
            var held = try input.read(upToCount: size) ?? Data()
            var index: UInt64 = 0
            while true {
                let next = held.count < size ? Data() : try input.read(upToCount: size) ?? Data()
                try autoreleasepool { try output.write(contentsOf: change(held, index, next.isEmpty)) }
                if next.isEmpty { break }
                held = next
                index += 1
            }
            try output.synchronize()
            if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
            try files.moveItem(at: draft, to: target)
        } catch {
            try? files.removeItem(at: draft)
            throw error
        }
    }
}

/// The owner's key as something to write down: 14 groups of four, the last one a check on the rest.
public enum RecoveryKey {
    private static let letters = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    public static func make() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }

    public static func words(_ key: Data) -> String {
        let text = encode(key, 52) + encode(Data(SHA256.hash(data: key)), 4)
        return stride(from: 0, to: text.count, by: 4).map { String(text.dropFirst($0).prefix(4)) }.joined(separator: "-")
    }

    /// `nil` when it was mistyped.
    public static func key(from typed: String) -> Data? {
        let text = typed.uppercased().filter { !$0.isWhitespace && $0 != "-" }
            .map { $0 == "O" ? "0" : $0 == "I" || $0 == "L" ? "1" : $0 }
        guard text.count == 56 else { return nil }
        var bytes = Data(), buffer = 0, bits = 0
        for letter in text.prefix(52) {
            guard let value = letters.firstIndex(of: letter) else { return nil }
            buffer = (buffer << 5 | value) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                bytes.append(UInt8(buffer >> bits & 0xFF))
            }
        }
        let key = bytes.prefix(32)
        return words(Data(key)).filter { $0 != "-" } == String(text) ? Data(key) : nil
    }

    private static func encode(_ data: Data, _ count: Int) -> String {
        var text = "", buffer = 0, bits = 0
        for byte in data + [0] {
            buffer = (buffer << 8 | Int(byte)) & 0xFFFF
            bits += 8
            while bits >= 5, text.count < count {
                bits -= 5
                text.append(letters[buffer >> bits & 31])
            }
        }
        return text
    }
}
