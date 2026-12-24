import AuthenticationServices
import MayaKit
import MayaUI
import SwiftUI

/// Google Drive in Settings: one step at a time until it is on, then what it holds.
struct BackupSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @State private var signInSheet = GoogleSignInSheet()
    @State private var typedKey = ""
    @State private var hasOwnKey = false
    @FocusState private var typing: Bool

    private var backup: BackupModel { model.backup }
    private var resting: Bool { backup.activity == .resting }

    var body: some View {
        let palette = MayaPalette(colorScheme)
        QuietSection("Google Drive") {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                if backup.account == nil {
                    signedOut(palette)
                } else if !backup.keyKept {
                    recoveryKey(palette)
                } else {
                    on(palette)
                }
                message(palette)
            }
            .padding(.top, MayaSpace.s8)
        }
    }

    @ViewBuilder
    private func signedOut(_ palette: MayaPalette) -> some View {
        @Bindable var backup = backup
        text("Recordings from the car are locked on this Mac, then kept in a folder called Maya in your Drive. Maya can only see files it made there.", palette)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            Text("Google client ID").font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
            HStack(spacing: MayaSpace.s12) {
                field("Ends in apps.googleusercontent.com", $backup.clientID, palette)
                Button("How to get one") {
                    openURL(URL(string: "https://github.com/harshabala/maya/blob/develop/docs/google-drive-setup.md")!)
                }
                .buttonStyle(QuietButtonStyle())
            }
            Text("It names Maya to Google. You make it once, and it isn't a password.")
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
        }
        Button("Sign in with Google") { Task { await backup.signIn(signInSheet.open) } }
            .buttonStyle(LotusButtonStyle())
            .disabled(!backup.clientReady || !resting)
    }

    @ViewBuilder
    private func recoveryKey(_ palette: MayaPalette) -> some View {
        text("Keep this recovery key somewhere other than this Mac. If this Mac is lost, it is the only way to open your recordings. Nobody can make you a new one.", palette)
        if hasOwnKey {
            HStack(spacing: MayaSpace.s12) {
                field("Recovery key", $typedKey, palette)
                Button("Use this key") { Task { await backup.useRecoveryKey(typedKey); if backup.keyKept { typedKey = "" } } }
                    .buttonStyle(LotusButtonStyle())
                    .disabled(typedKey.isEmpty)
            }
            Button("Use a new key instead") { hasOwnKey = false }.buttonStyle(QuietButtonStyle())
        } else {
            if let words = backup.recoveryWords {
                Text(words)
                    .font(MayaType.code)
                    .foregroundStyle(palette.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Recovery key")
                    .accessibilityValue(words)
            }
            HStack(spacing: MayaSpace.s12) {
                if let words = backup.recoveryWords {
                    Button("I've kept it, start uploading") { Task { await backup.keptRecoveryKey() } }
                        .buttonStyle(LotusButtonStyle())
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(words, forType: .string)
                    }
                    .buttonStyle(QuietButtonStyle())
                } else {
                    Button("Show the recovery key") { try? backup.showRecoveryKey() }.buttonStyle(LotusButtonStyle())
                }
                Button("I have one from another Mac") { hasOwnKey = true }.buttonStyle(QuietButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func on(_ palette: MayaPalette) -> some View {
        @Bindable var backup = backup
        HStack(spacing: MayaSpace.s12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(backup.account ?? "").font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
                Text(holding).font(MayaType.caption).foregroundStyle(palette.muted)
            }
            Spacer(minLength: 0)
            Button("Sign out") { Task { await backup.signOut() } }
                .buttonStyle(QuietButtonStyle())
                .disabled(!resting)
        }
        Rule()
        HStack(spacing: MayaSpace.s24) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Free space on this Mac").font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
                Text("Removes a recording here only after Google confirms it holds the same file.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
            Spacer(minLength: 0)
            Toggle("Free space on this Mac", isOn: $backup.freesSpace)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(palette.lotus)
        }
        HStack(spacing: MayaSpace.s12) {
            Button("Try it with a test file") { Task { await backup.tryOut() } }.buttonStyle(QuietButtonStyle())
            if backup.problem != nil {
                Button("Try uploading again") { Task { await backup.run() } }.buttonStyle(QuietButtonStyle())
            }
            if backup.onlyInDrive > 0 {
                Button("Bring recordings back") { Task { await backup.bringBack() } }.buttonStyle(QuietButtonStyle())
            }
        }
        .disabled(!resting)
    }

    private var holding: String {
        switch backup.activity {
        case .uploading(let index, let count) where count > 0: return "Uploading \(index) of \(count)"
        case .testing: return "Sending a test file there and back"
        case .bringingBack: return "Bringing recordings back"
        default: break
        }
        if backup.inDrive == 0, backup.onlyHere == 0 { return "Ready. Nothing recorded from the car yet." }
        let held = backup.inDrive == 1 ? "1 recording in Drive" : "\(backup.inDrive) recordings in Drive"
        return backup.onlyHere == 0 ? held : "\(held), \(backup.onlyHere) still only on this Mac"
    }

    @ViewBuilder
    private func message(_ palette: MayaPalette) -> some View {
        if let problem = backup.problem {
            line(.warning, problem, palette.tone(.watch), palette)
        } else if let note = backup.note {
            line(.checkCircle, note, palette.tone(.ok), palette)
        }
    }

    private func line(_ icon: IconName, _ words: String, _ color: Color, _ palette: MayaPalette) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
            Icon(icon, size: MayaIconSize.small).foregroundStyle(color)
            text(words, palette)
        }
        .accessibilityElement(children: .combine)
    }

    private func text(_ words: String, _ palette: MayaPalette) -> some View {
        Text(words)
            .font(MayaType.body)
            .foregroundStyle(palette.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ prompt: String, _ value: Binding<String>, _ palette: MayaPalette) -> some View {
        TextField(prompt, text: value)
            .textFieldStyle(.plain)
            .font(MayaType.body)
            .foregroundStyle(palette.text)
            .focused($typing)
            .padding(.horizontal, MayaSpace.s12)
            .frame(height: 28)
            .mayaControlChrome(focused: typing)
    }
}

/// The system's own sign-in sheet. The password is typed on Google's page, never in Maya.
@MainActor
final class GoogleSignInSheet: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var current: ASWebAuthenticationSession?

    func open(_ request: GoogleSession.Request) async throws -> URL {
        defer { current = nil }
        return try await withCheckedThrowingContinuation { done in
            let session = ASWebAuthenticationSession(url: request.url, callbackURLScheme: request.scheme) { url, error in
                if let url {
                    done.resume(returning: url)
                } else {
                    let closed = (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
                    done.resume(throwing: closed ? CancellationError() : error ?? URLError(.unknown))
                }
            }
            session.presentationContextProvider = self
            current = session
            session.start()
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor()
    }
}
