import CryptoKit
import Foundation

/// One request, one answer. Tests put a stand-in for Google here.
public protocol WebTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// Waits for a better connection rather than using a hotspot or Low Data Mode.
public struct LiveTransport: WebTransport {
    private let session: URLSession

    public init() {
        let settings = URLSessionConfiguration.ephemeral
        settings.allowsExpensiveNetworkAccess = false
        settings.allowsConstrainedNetworkAccess = false
        settings.timeoutIntervalForRequest = 60
        session = URLSession(configuration: settings)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

public enum BackupFailure: Error, Equatable {
    case signInAgain, permissionDeclined, driveFull, badClient
    case changedInTransit, missingInDrive, refused(Int)

    public var sentence: String {
        switch self {
        case .signInAgain: "Google asked for you to sign in again."
        case .permissionDeclined: "Google didn't give permission to save files. Sign in again and leave that box ticked."
        case .driveFull: "Your Google Drive is full."
        case .badClient: "Google doesn't recognise that client ID."
        case .changedInTransit: "What reached Drive isn't what was sent, so the copy on this Mac was kept."
        case .missingInDrive: "A recording is no longer in Drive."
        case .refused(let code): "Google Drive refused the request (code \(code))."
        }
    }
}

/// Google sign-in for an installed app: the system's sign-in sheet, PKCE, no client secret.
/// Maya can only see files it made itself (`drive.file`).
public actor GoogleSession {
    public static let scope = "https://www.googleapis.com/auth/drive.file"
    static let refreshName = "google-refresh"

    public struct Request: Sendable {
        public let url: URL
        /// What Google sends the browser back to. Only Maya's sign-in sheet listens for it.
        public let scheme: String
        let redirect: String, verifier: String, state: String
    }

    private let clientID: String
    private let secrets: any SecretStore
    private let web: any WebTransport
    private var access: (token: String, until: Date)?

    public init(clientID: String, secrets: any SecretStore, web: any WebTransport) {
        self.clientID = clientID
        self.secrets = secrets
        self.web = web
    }

    /// A client ID looks like `123-abc.apps.googleusercontent.com`.
    public static func valid(_ clientID: String) -> Bool {
        clientID.range(of: #"^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$"#, options: .regularExpression) != nil
    }

    public static func request(clientID: String) -> Request {
        let random = { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.urlSafe }
        let (verifier, state) = (random(), random())
        let scheme = clientID.split(separator: ".").reversed().joined(separator: ".")
        let redirect = scheme + ":/signed-in"
        var parts = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        parts.queryItems = [
            .init(name: "client_id", value: clientID), .init(name: "redirect_uri", value: redirect),
            .init(name: "response_type", value: "code"), .init(name: "scope", value: scope),
            .init(name: "code_challenge", value: Data(SHA256.hash(data: Data(verifier.utf8))).urlSafe),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "state", value: state),
        ]
        return Request(url: parts.url!, scheme: scheme, redirect: redirect, verifier: verifier, state: state)
    }

    public func finish(_ request: Request, callback: URL) async throws {
        let answer = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { name in answer.first { $0.name == name }?.value }
        guard value("state") == request.state else { throw BackupFailure.signInAgain }
        guard let code = value("code") else {
            throw value("error") == "access_denied" ? BackupFailure.permissionDeclined : .signInAgain
        }
        let tokens = try await exchange([
            "grant_type": "authorization_code", "code": code,
            "code_verifier": request.verifier, "redirect_uri": request.redirect,
        ])
        guard tokens.scope?.split(separator: " ").contains(Substring(Self.scope)) == true else { throw BackupFailure.permissionDeclined }
        guard let refresh = tokens.refresh_token else { throw BackupFailure.signInAgain }
        try secrets.write(Self.refreshName, Data(refresh.utf8))
    }

    public func token(fresh: Bool = false) async throws -> String {
        if !fresh, let access, access.until > Date() { return access.token }
        guard let saved = try secrets.read(Self.refreshName) else { throw BackupFailure.signInAgain }
        return try await exchange(["grant_type": "refresh_token", "refresh_token": String(decoding: saved, as: UTF8.self)]).access_token
    }

    /// Tells Google to forget Maya, then forgets it here whether or not Google answered.
    public func signOut() async throws {
        if let saved = try secrets.read(Self.refreshName) {
            _ = try? await web.send(form("https://oauth2.googleapis.com/revoke", ["token": String(decoding: saved, as: UTF8.self)]))
        }
        access = nil
        try secrets.write(Self.refreshName, nil)
    }

    private struct Tokens: Decodable {
        var access_token: String
        var expires_in: Double
        var refresh_token: String?
        var scope: String?
    }

    private func exchange(_ fields: [String: String]) async throws -> Tokens {
        let (data, response) = try await web.send(form("https://oauth2.googleapis.com/token", fields.merging(["client_id": clientID]) { $1 }))
        guard response.statusCode == 200 else {
            struct Problem: Decodable { var error: String }
            switch (try? JSONDecoder().decode(Problem.self, from: data))?.error {
            case "invalid_grant": throw BackupFailure.signInAgain
            case "invalid_client", "unauthorized_client": throw BackupFailure.badClient
            default: throw BackupFailure.refused(response.statusCode)
            }
        }
        let tokens = try JSONDecoder().decode(Tokens.self, from: data)
        access = (tokens.access_token, Date().addingTimeInterval(tokens.expires_in - 60))
        return tokens
    }

    private func form(_ address: String, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: address)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        request.httpBody = Data(fields.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: plain)!)" }.joined(separator: "&").utf8)
        return request
    }
}

extension Data {
    var urlSafe: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
