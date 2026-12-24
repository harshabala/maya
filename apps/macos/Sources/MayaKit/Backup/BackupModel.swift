import Foundation
import Observation

/// Google Drive as Settings shows it. Off until the owner signs in and has kept their recovery key.
@MainActor
@Observable
public final class BackupModel {
    public enum Activity: Equatable, Sendable {
        case resting, signingIn, uploading(Int, of: Int), testing, bringingBack
    }

    public private(set) var activity = Activity.resting
    public private(set) var problem: String?
    /// Good news from the last thing the owner asked for.
    public private(set) var note: String?
    public private(set) var account: String?
    public private(set) var recoveryWords: String?
    public private(set) var inDrive = 0
    public private(set) var onlyHere = 0
    public private(set) var onlyInDrive = 0

    public var clientID: String { didSet { settings.set(clientID, forKey: "maya.backup.client") } }
    public private(set) var keyKept: Bool
    /// Whether a recording leaves this Mac once Drive is known to hold it.
    public var freesSpace: Bool { didSet { settings.set(freesSpace, forKey: "maya.backup.frees") } }

    public var clientReady: Bool { GoogleSession.valid(clientID) }
    public var isOn: Bool { account != nil && keyKept }

    private static let keyName = "recovery-key"
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private let secrets: any SecretStore
    @ObservationIgnored private let web: any WebTransport
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var engine: BackupEngine?
    @ObservationIgnored private var session: GoogleSession?
    @ObservationIgnored private var recordings: [Recording] = []

    public init(
        settings: UserDefaults = .standard, secrets: any SecretStore = KeychainStore(),
        web: any WebTransport = LiveTransport(), dataFolder: URL = BackupModel.dataFolder()
    ) {
        self.settings = settings
        self.secrets = secrets
        self.web = web
        folder = dataFolder.appendingPathComponent("backup", isDirectory: true)
        clientID = settings.string(forKey: "maya.backup.client") ?? ""
        keyKept = settings.bool(forKey: "maya.backup.keyKept")
        freesSpace = settings.object(forKey: "maya.backup.frees") as? Bool ?? true
        account = settings.string(forKey: "maya.backup.account")
    }

    /// The same folder the core uses.
    public nonisolated static func dataFolder(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        environment["MAYA_DATA_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Maya")
    }

    /// `browser` shows Google's own page and returns where it ended. Maya never sees the password.
    public func signIn(_ browser: (GoogleSession.Request) async throws -> URL) async {
        guard clientReady else { problem = BackupFailure.badClient.sentence; return }
        await work(.signingIn) {
            let session = GoogleSession(clientID: clientID, secrets: secrets, web: web)
            let request = GoogleSession.request(clientID: clientID)
            try await session.finish(request, callback: browser(request))
            let email = try await DriveClient(session: session, web: web).account()
            if try secrets.read(Self.keyName) == nil {
                try secrets.write(Self.keyName, RecoveryKey.make())
                setKept(false)
            }
            self.session = session
            engine = nil
            account = email
            settings.set(email, forKey: "maya.backup.account")
            if !keyKept { try showRecoveryKey() }
        }
        if isOn { await run() }
    }

    public func showRecoveryKey() throws { recoveryWords = try secrets.read(Self.keyName).map(RecoveryKey.words) }

    public func keptRecoveryKey() async {
        recoveryWords = nil
        setKept(true)
        await run()
    }

    /// For a Mac that joins recordings another one made. Only before anything was locked with this Mac's key.
    public func useRecoveryKey(_ typed: String) async {
        guard let key = RecoveryKey.key(from: typed) else {
            problem = "That isn't a recovery key. Check it for a mistyped letter."
            return
        }
        do {
            try secrets.write(Self.keyName, key)
            engine = nil
            problem = nil
            await keptRecoveryKey()
        } catch { problem = Self.sentence(error) }
    }

    public func signOut() async {
        await work(.signingIn) {
            // The recovery key stays: without it, what is in Drive could not be opened again.
            try await (session ?? GoogleSession(clientID: clientID, secrets: secrets, web: web)).signOut()
            account = nil
            settings.removeObject(forKey: "maya.backup.account")
            engine = nil
            session = nil
            recoveryWords = nil
        }
    }

    /// Only recordings from the car. The core lists one after it has ended, so none is still being written. Demo and replayed files stay out of Drive.
    public func update(_ sessions: [SessionSummary]) async {
        let logs = folder.deletingLastPathComponent().appendingPathComponent("logs").standardizedFileURL.path + "/"
        recordings = sessions.filter { $0.sourceKind == "serial" }.compactMap { session in
            guard let path = session.rawLogPath else { return nil }
            let file = URL(fileURLWithPath: path).standardizedFileURL
            return file.path.hasPrefix(logs) ? Recording(id: session.id, file: file) : nil
        }
        await run()
    }

    public func run() async {
        guard isOn, activity == .resting, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        await work(.uploading(0, of: 0)) {
            let engine = try ready()
            let ledger = await engine.ledger
            let waiting = recordings.filter { ledger[$0.id]?.inDrive != true && FileManager.default.fileExists(atPath: $0.file.path) }
            for (index, recording) in waiting.enumerated() {
                activity = .uploading(index + 1, of: waiting.count)
                try await engine.upload(recording)
                await count(engine)
            }
            for recording in recordings where freesSpace { try await engine.free(recording) }
            await count(engine)
        }
    }

    public func tryOut() async {
        await work(.testing) {
            try await ready().tryOut()
            note = "It works. A test file went to Drive, came back the same, and was removed."
        }
    }

    public func bringBack() async {
        await work(.bringingBack) {
            let engine = try ready()
            for (id, entry) in await engine.ledger where !entry.onThisMac { try await engine.bringBack(id) }
            await count(engine)
        }
    }

    private func setKept(_ kept: Bool) {
        keyKept = kept
        settings.set(kept, forKey: "maya.backup.keyKept")
    }

    private func ready() throws -> BackupEngine {
        if let engine { return engine }
        guard let key = try secrets.read(Self.keyName) else { throw BackupFailure.signInAgain }
        let session = session ?? GoogleSession(clientID: clientID, secrets: secrets, web: web)
        self.session = session
        let made = try BackupEngine(folder: folder, drive: DriveClient(session: session, web: web), key: key)
        engine = made
        return made
    }

    private func count(_ engine: BackupEngine) async {
        let ledger = await engine.ledger
        inDrive = ledger.values.filter(\.inDrive).count
        onlyInDrive = ledger.values.filter { !$0.onThisMac }.count
        onlyHere = recordings.filter { ledger[$0.id]?.inDrive != true }.count
    }

    private func work(_ kind: Activity, _ body: () async throws -> Void) async {
        guard activity == .resting else { return }
        activity = kind
        (problem, note) = (nil, nil)
        do { try await body() } catch is CancellationError {} catch { problem = Self.sentence(error) }
        activity = .resting
    }

    #if DEBUG
    /// Poses a state for screen captures. Touches neither Google nor the keychain.
    public func pose(account: String?, words: String?, kept: Bool, inDrive: Int, note: String?) {
        self.account = account
        recoveryWords = words
        keyKept = kept
        self.inDrive = inDrive
        onlyInDrive = inDrive
        self.note = note
        activity = .resting
    }
    #endif

    static func sentence(_ error: Error) -> String {
        switch error {
        case let error as BackupFailure: error.sentence
        case is URLError: "Google Drive can't be reached on this connection. Everything is still on this Mac, and Maya will try again."
        case is RecordingCipher.Failure: "A recording couldn't be opened with this recovery key."
        case is KeychainStore.Failure: "This Mac's keychain didn't let Maya in."
        default: error.localizedDescription
        }
    }
}
