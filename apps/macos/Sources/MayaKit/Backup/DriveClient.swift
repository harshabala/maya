import Foundation

public struct DriveFile: Decodable, Equatable, Sendable {
    public var id: String
    public var name: String?
    public var size: String?
    public var sha256Checksum: String?
    public var trashed: Bool?

    func holds(sha256: String, size: Int) -> Bool {
        sha256Checksum == sha256 && self.size == String(size) && trashed != true
    }
}

/// The few Google Drive calls Maya makes. https://developers.google.com/workspace/drive/api
public actor DriveClient {
    public enum Progress: Equatable, Sendable { case at(Int), done(DriveFile), expired }

    static let folderName = "Maya"
    /// Google wants pieces in multiples of 256 KiB.
    let piece: Int
    private let session: GoogleSession
    private let web: any WebTransport
    private let pause: @Sendable (Int) async throws -> Void
    private var folderID: String?

    public init(
        session: GoogleSession, web: any WebTransport, piece: Int = 8 << 20,
        pause: @escaping @Sendable (Int) async throws -> Void = { try await Task.sleep(for: .seconds(1 << $0)) }
    ) {
        self.session = session
        self.web = web
        self.piece = piece
        self.pause = pause
    }

    public func account() async throws -> String {
        struct About: Decodable { struct User: Decodable { var emailAddress: String }; var user: User }
        return try await get(About.self, "about", ["fields": "user(emailAddress)"]).user.emailAddress
    }

    /// Every recording Maya has put in its folder.
    public func files(named name: String? = nil) async throws -> [DriveFile] {
        struct Page: Decodable { var files: [DriveFile]; var nextPageToken: String? }
        var query = "'\(try await folder())' in parents and trashed = false"
        if let name { query += " and name = '\(name)'" }
        var found: [DriveFile] = [], next: String?
        repeat {
            var fields = ["q": query, "pageSize": "1000", "fields": "nextPageToken,files(id,name,size,sha256Checksum)"]
            fields["pageToken"] = next
            let page = try await get(Page.self, "files", fields)
            found += page.files
            next = page.nextPageToken
        } while next != nil
        return found
    }

    public func file(_ id: String) async throws -> DriveFile {
        try await get(DriveFile.self, "files/\(id)", ["fields": "id,name,size,sha256Checksum,trashed"])
    }

    public func begin(_ name: String, size: Int) async throws -> URL {
        var request = URLRequest(url: address("upload/drive/v3/files", ["uploadType": "resumable"]))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        let parent = try await folder()
        request.setValue(String(size), forHTTPHeaderField: "X-Upload-Content-Length")
        request.httpBody = try JSONEncoder().encode(NewFile(name: name, mimeType: "application/octet-stream", parents: [parent]))
        let (_, response) = try await send(request)
        guard let place = response.value(forHTTPHeaderField: "Location").flatMap(URL.init), place.scheme == "https",
              place.host == "www.googleapis.com" else { throw BackupFailure.refused(response.statusCode) }
        return place
    }

    /// Asks how much of an upload arrived.
    public func progress(_ upload: URL, size: Int) async throws -> Progress {
        try await put(upload, Data(), range: "bytes */\(size)")
    }

    public func send(_ data: Data, at offset: Int, of size: Int, to upload: URL) async throws -> Progress {
        try await put(upload, data, range: "bytes \(offset)-\(offset + data.count - 1)/\(size)")
    }

    /// Fetched in pieces, so a long recording is never held in memory.
    public func download(_ file: DriveFile, to target: URL) async throws {
        guard let size = file.size.flatMap(Int.init) else { throw BackupFailure.missingInDrive }
        guard FileManager.default.createFile(atPath: target.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let output = try FileHandle(forWritingTo: target)
        defer { try? output.close() }
        var at = 0
        while at < size {
            var request = URLRequest(url: address("drive/v3/files/\(file.id)", ["alt": "media"]))
            request.setValue("bytes=\(at)-\(min(at + piece, size) - 1)", forHTTPHeaderField: "Range")
            let (data, _) = try await send(request)
            guard !data.isEmpty, at + data.count <= size else { throw BackupFailure.changedInTransit }
            try output.write(contentsOf: data)
            at += data.count
        }
    }

    /// Only for the test file Maya has just made.
    public func delete(_ id: String) async throws {
        var request = URLRequest(url: address("drive/v3/files/\(id)"))
        request.httpMethod = "DELETE"
        _ = try await send(request)
    }

    // MARK: Requests

    private struct NewFile: Encodable { var name: String; var mimeType: String; var parents: [String]? }

    private func folder() async throws -> String {
        if let folderID { return folderID }
        struct Page: Decodable { var files: [DriveFile] }
        let kind = "application/vnd.google-apps.folder"
        let known = try await get(Page.self, "files", [
            "q": "name = '\(Self.folderName)' and mimeType = '\(kind)' and trashed = false", "fields": "files(id)", "orderBy": "createdTime",
        ])
        if let id = known.files.first?.id { folderID = id; return id }
        var request = URLRequest(url: address("drive/v3/files", ["fields": "id"]))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(NewFile(name: Self.folderName, mimeType: kind))
        let id = try JSONDecoder().decode(DriveFile.self, from: await send(request).0).id
        folderID = id
        return id
    }

    private func address(_ path: String, _ query: [String: String] = [:]) -> URL {
        var parts = URLComponents(string: "https://www.googleapis.com/" + path)!
        if !query.isEmpty { parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        // A bare "+" would be read as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }

    private func get<T: Decodable>(_ type: T.Type, _ path: String, _ query: [String: String]) async throws -> T {
        try JSONDecoder().decode(type, from: await send(URLRequest(url: address("drive/v3/" + path, query))).0)
    }

    /// The upload's own address is its permission, so it goes without the sign-in.
    private func put(_ upload: URL, _ data: Data, range: String) async throws -> Progress {
        var request = URLRequest(url: upload)
        request.httpMethod = "PUT"
        request.httpBody = data
        request.setValue(range, forHTTPHeaderField: "Content-Range")
        let (body, response) = try await web.send(request)
        switch response.statusCode {
        case 200, 201: return .done(try JSONDecoder().decode(DriveFile.self, from: body))
        case 308:
            let last = response.value(forHTTPHeaderField: "Range")?.split(separator: "-").last.flatMap { Int($0) }
            return .at(last.map { $0 + 1 } ?? 0)
        case 404, 410: return .expired
        default: throw problem(response.statusCode, body)
        }
    }

    private func send(_ original: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var renewed = false, tries = 0
        while true {
            var request = original
            request.setValue("Bearer " + (try await session.token(fresh: renewed && tries == 0)), forHTTPHeaderField: "Authorization")
            do {
                let (data, response) = try await web.send(request)
                switch response.statusCode {
                case 200..<300: return (data, response)
                case 401 where !renewed: renewed = true; tries = 0; continue
                case 429, 500...599:
                    if tries >= 4 { throw BackupFailure.refused(response.statusCode) }
                default: throw problem(response.statusCode, data)
                }
            } catch let error as URLError {
                // Making something twice is worse than trying again later.
                if tries >= 4 || request.httpMethod == "POST" || error.code == .cancelled { throw error }
            }
            try await pause(tries)
            tries += 1
        }
    }

    private func problem(_ code: Int, _ body: Data) -> BackupFailure {
        switch code {
        case 401: .signInAgain
        case 404: .missingInDrive
        case 403 where String(decoding: body, as: UTF8.self).contains("storageQuotaExceeded"): .driveFull
        default: .refused(code)
        }
    }
}
