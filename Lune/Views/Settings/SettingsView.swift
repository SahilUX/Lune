import AppKit
import SwiftUI

/// A page inside Settings, below the list of sections.
enum SettingsPage: Hashable {
    case server, playback, cache, lastfm
    /// A pinned certificate, by host.
    case certificate(String)

    var title: String {
        switch self {
        case .server: "Server"
        case .playback: "Playback"
        case .cache: "Cache"
        case .lastfm: "Last.fm"
        case .certificate(let host): host
        }
    }
}

/// Settings, a page in the main window reached from the bottom of the sidebar (design.md 1f.2).
/// The first page lists the sections as rows (1e.2); each opens its own page with Back.
struct SettingsView: View {
    @Environment(LibraryStore.self) private var library
    @State private var path: [SettingsPage] = []
    @State private var serverDraft = ServerDraft()
    @State private var titleHidden = false
    @State private var cacheBytes: Int64 = 0
    @AppStorage("localFormat") private var localFormat = ""
    @AppStorage("remoteFormat") private var remoteFormat = ""
    @AppStorage("localBitrate") private var localBitrate = 0
    @AppStorage("remoteBitrate") private var remoteBitrate = 0
    @AppStorage("lastfmUsername") private var lastfmUsername = ""
    @State private var lastfmNeedsSignIn = false

    var body: some View {
        VStack(spacing: 0) {
            LuneTopBar(title: path.last?.title ?? "Settings", showsTitle: titleHidden,
                       back: path.isEmpty ? nil : { path.removeLast() })
            Group {
                switch path.last {
                case nil: root
                case .server: ServerSettingsPage(draft: serverDraft, path: $path, titleHidden: $titleHidden)
                case .playback: PlaybackSettingsPage(titleHidden: $titleHidden)
                case .cache: CacheSettingsPage(cacheBytes: $cacheBytes, titleHidden: $titleHidden)
                case .lastfm: LastFMSettingsPage(titleHidden: $titleHidden)
                case .certificate(let host):
                    CertificatePage(host: host, titleHidden: $titleHidden) { path.removeLast() }
                }
            }
        }
        .background(LuneColor.ground)
        .onChange(of: path) { _, _ in titleHidden = false }
        .task {
            #if DEBUG
            if SnapshotMode.isActive { return }
            #endif
            cacheBytes = await Self.storedBytes()
        }
        .task(id: path) { lastfmNeedsSignIn = await LastFMClient.shared.needsSignIn }
        #if DEBUG
        .onAppear {
            guard let scenario = SnapshotState.current else { return }
            cacheBytes = scenario == .cacheCleared ? 0 : 1_288_490_189
            path = scenario.settingsPage.map { [$0] } ?? []
        }
        #endif
    }

    private var root: some View {
        SettingsScroll(titleHidden: $titleHidden) {
            LunePageHeader(title: "Settings")
                .luneTitleAnchor(isHidden: $titleHidden)
                .padding(.bottom, 16)
            VStack(spacing: 4) {
                row(.server, icon: "server.rack", detail: serverDetail)
                row(.playback, icon: "speaker.wave.2", detail: playbackDetail)
                row(.cache, icon: "internaldrive",
                    detail: "\(ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file)) stored")
                row(.lastfm, icon: "dot.radiowaves.left.and.right",
                    detail: lastfmDetail)
            }
        }
    }

    private func row(_ page: SettingsPage, icon: String, detail: String) -> some View {
        Button { path.append(page) } label: {
            LuneRowContent(name: page.title, detail: detail) { LuneRowIcon(systemImage: icon) }
        }
        .buttonStyle(RowButtonStyle())
    }

    private var serverDetail: String {
        guard let config = library.serverConfig else { return "Not set up" }
        let host = [config.remoteURL, config.localURL].compactMap { $0 }.first { !$0.isEmpty }
            .flatMap { URL(string: $0)?.host() } ?? "Server"
        return "\(host) · \(config.username)"
    }

    private var lastfmDetail: String {
        if lastfmUsername.isEmpty { return "Not connected" }
        return lastfmNeedsSignIn ? "Sign in again" : "Connected as \(lastfmUsername)"
    }

    private var playbackDetail: String {
        "\(Self.formatName(localFormat)) at home · \(Self.formatName(remoteFormat)) away"
    }

    /// Songs and artwork on disk.
    static func storedBytes() async -> Int64 {
        let songs = await TrackCache.shared.totalBytes()
        let artwork = await ImageCache.shared.totalBytes()
        return songs + artwork
    }

    static func formatName(_ format: String) -> String {
        format.isEmpty ? "Original" : format.uppercased() == "OPUS" ? "Opus" : format.uppercased()
    }
}

// MARK: - Page scaffold

/// A settings page's scroll view: a centred column at most 560 wide, the large title first.
private struct SettingsScroll<Content: View>: View {
    @Binding var titleHidden: Bool
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, LuneMetric.pagePadding)
            .padding(.top, 8)
            .padding(.bottom, 32)
            // Centred, so the form lines up with the centred dock under it (1f.5).
            .frame(maxWidth: .infinity)
        }
        .lunePageScrollSpace()
    }
}

/// Names each removed login whose copy from Lune 1.1 or earlier macOS kept.
private struct OldLoginNotes: View {
    let secrets: [StoredSecret]
    @Environment(LibraryStore.self) private var library

    var body: some View {
        ForEach(secrets.filter(library.leftoverSecrets.contains), id: \.self) { secret in
            Label(LeftoverSecrets.note(for: secret), systemImage: "info.circle")
                .font(LuneFont.meta)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
    }
}

// MARK: - Server

/// The Server page's fields, including unsaved edits. `SettingsView` owns it because the page
/// is rebuilt after Back from another page, such as a certificate.
@MainActor @Observable
final class ServerDraft {
    var localURL = ""
    var remoteURL = ""
    var username = ""
    var password = ""
    var apiKey = ""
    var signInMethod: AuthMethod = .password
    private var isFilled = false

    /// Fills the fields from the saved server, the first time only.
    func fillOnce(from config: ServerConfig?) {
        guard !isFilled else { return }
        isFilled = true
        guard let config else { return }
        localURL = config.localURL ?? ""
        remoteURL = config.remoteURL ?? ""
        username = config.username
        signInMethod = config.signInMethod
    }
}

private struct ServerSettingsPage: View {
    @Bindable var draft: ServerDraft
    @Binding var path: [SettingsPage]
    @Binding var titleHidden: Bool
    @Environment(LibraryStore.self) private var library
    @State private var isVerifying = false
    @State private var result: ServerResult?
    @State private var untrustedCertificate: UntrustedCertificate?
    @State private var trustedHosts: [String] = []

    private enum ServerResult: Equatable {
        case connected, saved
        case failed(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsScroll(titleHidden: $titleHidden) {
                LunePageHeader(title: "Server", subtitle: "Lune tries the local address first, then the remote one.")
                    .luneTitleAnchor(isHidden: $titleHidden)
                    .padding(.bottom, 20)

                if case .failed(let message) = result {
                    LuneErrorBox(title: "Couldn't connect", message: message)
                        .padding(.bottom, 16)
                }

                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        LuneField(label: "Local address", note: "optional") {
                            TextField("", text: $draft.localURL, prompt: Text("http://192.168.1.100:4533"))
                                .textContentType(.URL)
                        }
                        PlainHTTPNote(address: draft.localURL)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        LuneField(label: "Remote address", note: "optional") {
                            TextField("", text: $draft.remoteURL, prompt: Text("https://music.example.com"))
                                .textContentType(.URL)
                        }
                        PlainHTTPNote(address: draft.remoteURL)
                    }
                    LuneField(label: "Username") {
                        TextField("", text: $draft.username)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Sign in with").font(LuneFont.label)
                        LuneSegmented(options: [("Password", AuthMethod.password), ("API key", AuthMethod.apiKey)],
                                      selection: $draft.signInMethod)
                    }
                    switch draft.signInMethod {
                    case .password:
                        LuneField(label: "Password") { SecureField("", text: $draft.password) }
                    case .apiKey:
                        LuneField(label: "API key",
                                  helper: "An OpenSubsonic API key (Navidrome 0.65.0 and later). Lune sends it instead of your password.") {
                            SecureField("", text: $draft.apiKey)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button { Task { await testConnection() } } label: {
                        Label("Test connection", systemImage: "bolt.horizontal")
                    }
                    .buttonStyle(LunePlainButtonStyle())
                    .disabled(!canSubmit || isVerifying)
                    if isVerifying {
                        ProgressView().controlSize(.small).accessibilityLabel("Testing the connection")
                    } else if let resultLine {
                        Label(resultLine, systemImage: "checkmark.circle.fill")
                            .font(LuneFont.detail)
                            .foregroundStyle(LuneColor.inkMuted)
                    }
                }
                .padding(.top, 12)

                OldLoginNotes(secrets: [.serverPassword, .serverAPIKey])

                if !trustedHosts.isEmpty {
                    LuneSectionHeading("Trusted certificates")
                        .padding(.top, 28)
                        .padding(.bottom, 6)
                    VStack(spacing: 4) {
                        ForEach(trustedHosts, id: \.self) { host in
                            Button { path.append(.certificate(host)) } label: {
                                LuneRowContent(name: host, detail: "Pinned certificate") {
                                    LuneRowIcon(systemImage: "lock.fill")
                                }
                            }
                            .buttonStyle(RowButtonStyle())
                            .accessibilityHint("Shows the pinned certificate")
                        }
                    }
                }
            }

            LuneFooter {
                Button("Save") { save() }
                    .buttonStyle(LunePrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit || isVerifying)
            }
        }
        .onAppear(perform: prefill)
        .certificateTrustPrompt($untrustedCertificate) {
            trustedHosts = ServerTrust.shared.trustedHosts
            Task { await testConnection() }
        }
    }

    private var resultLine: String? {
        switch result {
        case .connected: "Connected"
        case .saved: "Saved"
        default: nil
        }
    }

    private func prefill() {
        // Trusted hosts are read on every appearance, so a forgotten certificate drops off.
        trustedHosts = ServerTrust.shared.trustedHosts
        draft.fillOnce(from: library.serverConfig)
        #if DEBUG
        if let scenario = SnapshotState.current {
            draft.password = "demo-password"
            trustedHosts = ["music.example.com"]
            result = scenario == .serverOK ? .connected : nil
        }
        #endif
    }

    private var enteredCredential: SubsonicCredential {
        switch draft.signInMethod {
        case .password: .password(draft.password)
        case .apiKey: .apiKey(draft.apiKey)
        }
    }

    private var canSubmit: Bool {
        guard !(draft.localURL.isEmpty && draft.remoteURL.isEmpty), !draft.username.isEmpty else { return false }
        switch draft.signInMethod {
        case .password: return !draft.password.isEmpty
        case .apiKey: return !draft.apiKey.isEmpty
        }
    }

    private func save() {
        let config = ServerConfig(localURL: draft.localURL, remoteURL: draft.remoteURL, username: draft.username)
        do {
            try library.saveServerConfig(config, credential: enteredCredential)
            result = .saved
        } catch {
            result = .failed("Couldn't save: \(error.localizedDescription)")
        }
    }

    private func testConnection() async {
        isVerifying = true
        result = nil
        let config = ServerConfig(localURL: draft.localURL, remoteURL: draft.remoteURL, username: draft.username)
        // The test points the shared client at whatever is typed here; put the saved server
        // back afterwards so leaving Settings without saving doesn't leave bad credentials live.
        defer { library.restoreSavedServerConfig() }
        await SubsonicClient.shared.configure(config: config, credential: enteredCredential)
        do {
            try await SubsonicClient.shared.ping()
            result = .connected
        } catch {
            if let cert = error as? UntrustedCertificate {
                untrustedCertificate = cert
            } else {
                result = .failed(error.localizedDescription)
            }
        }
        isVerifying = false
    }
}

/// A pinned certificate's own page; forgetting it is the destructive action at the end.
private struct CertificatePage: View {
    let host: String
    @Binding var titleHidden: Bool
    let didForget: () -> Void

    var body: some View {
        SettingsScroll(titleHidden: $titleHidden) {
            LunePageHeader(title: host, subtitle: "Pinned certificate")
                .luneTitleAnchor(isHidden: $titleHidden)
                .padding(.bottom, 16)
            Text("Lune connects to \(host) only while it presents the exact certificate you approved. If you forget it, Lune asks again the next time the server presents a certificate macOS can't verify.")
                .font(LuneFont.body)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            LuneDestructiveButton(title: "Forget \(host)",
                                  systemImage: "minus.circle",
                                  confirmTitle: "Forget the certificate for \(host)?",
                                  message: "Lune stops trusting it until you approve it again.",
                                  confirmLabel: "Forget certificate") {
                ServerTrust.shared.forget(host: host)
                didForget()
            }
            .padding(.top, 32)
        }
    }
}

// MARK: - Playback

private struct PlaybackSettingsPage: View {
    @Binding var titleHidden: Bool
    @AppStorage("localFormat") private var localFormat = ""
    @AppStorage("localBitrate") private var localBitrate = 0
    @AppStorage("remoteFormat") private var remoteFormat = ""
    @AppStorage("remoteBitrate") private var remoteBitrate = 0
    @AppStorage("menuBarEnabled") private var menuBarEnabled = true
    @AppStorage("pipHidesMainWindow") private var pipHidesMainWindow = false
    @Bindable private var player = PlayerEngine.shared

    private static let levelling: [(String, ReplayGainMode)] = [
        ("Off", .off), ("By song", .track), ("By album", .album),
    ]
    private static let formats: [(String, String)] = [
        ("Original", ""), ("MP3", "mp3"), ("AAC", "aac"), ("FLAC", "flac"), ("Opus", "opus"),
    ]
    private static let bitrates: [(String, Int)] = [
        ("Original", 0), ("320 kbps", 320), ("256 kbps", 256), ("192 kbps", 192), ("128 kbps", 128),
    ]

    var body: some View {
        SettingsScroll(titleHidden: $titleHidden) {
            LunePageHeader(title: "Playback", subtitle: "Changes apply right away.")
                .luneTitleAnchor(isHidden: $titleHidden)

            LuneSectionHeading("On your network").padding(.top, 16).padding(.bottom, 6)
            formatRow($localFormat)
            bitrateRow($localBitrate)

            LuneSectionHeading("Away from home").padding(.top, 28).padding(.bottom, 6)
            formatRow($remoteFormat)
            bitrateRow($remoteBitrate)

            LuneSectionHeading("Sound").padding(.top, 28).padding(.bottom, 6)
            LuneMenuRow(name: "Volume levelling",
                        value: Self.levelling.first { $0.1 == player.replayGainMode }?.0 ?? "Off") {
                Picker("Volume levelling", selection: $player.replayGainMode) {
                    ForEach(Self.levelling, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Text("Turns louder songs down, using the ReplayGain tags in your music. Songs without tags play as they are.")
                .font(LuneFont.detail)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)

            LuneSectionHeading("Windows").padding(.top, 28).padding(.bottom, 6)
            LuneSwitchRow(name: "Menu bar player", detail: "Show what's playing in the menu bar.",
                          isOn: $menuBarEnabled)
            LuneSwitchRow(name: "Hide Lune in picture in picture",
                          detail: "The main window hides while the small player is open.",
                          isOn: $pipHidesMainWindow)
        }
    }

    private func formatRow(_ selection: Binding<String>) -> some View {
        LuneMenuRow(name: "Format", value: Self.formats.first { $0.1 == selection.wrappedValue }?.0 ?? "Original") {
            Picker("Format", selection: selection) {
                ForEach(Self.formats, id: \.1) { Text($0.0).tag($0.1) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    private func bitrateRow(_ selection: Binding<Int>) -> some View {
        LuneMenuRow(name: "Bitrate", value: Self.bitrates.first { $0.1 == selection.wrappedValue }?.0 ?? "Original") {
            Picker("Bitrate", selection: selection) {
                ForEach(Self.bitrates, id: \.1) { Text($0.0).tag($0.1) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }
}

// MARK: - Cache

private struct CacheSettingsPage: View {
    @Binding var cacheBytes: Int64
    @Binding var titleHidden: Bool
    @AppStorage("cacheSizeGB") private var cacheSizeGB = 2

    private static let limits: [(String, Int)] = [
        ("1 GB", 1), ("2 GB", 2), ("5 GB", 5), ("10 GB", 10), ("Unlimited", 0),
    ]

    var body: some View {
        SettingsScroll(titleHidden: $titleHidden) {
            LunePageHeader(title: "Cache", subtitle: "Songs you've played are kept so they replay without the network.")
                .luneTitleAnchor(isHidden: $titleHidden)

            VStack(alignment: .leading, spacing: 6) {
                Text(ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file))
                    .font(LuneFont.numeral)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("songs and artwork stored on this Mac")
                    .font(LuneFont.detail)
                    .foregroundStyle(LuneColor.inkMuted)
            }
            .accessibilityElement(children: .combine)
            .padding(.top, 24)

            LuneMenuRow(name: "Size limit", value: Self.limits.first { $0.1 == cacheSizeGB }?.0 ?? "\(cacheSizeGB) GB") {
                Picker("Size limit", selection: $cacheSizeGB) {
                    ForEach(Self.limits, id: \.1) { Text($0.0).tag($0.1) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            .padding(.top, 20)

            LuneDestructiveButton(title: "Clear the cache",
                                  confirmTitle: "Clear the cache?",
                                  message: "Lune removes its offline songs and artwork. They download again when you play them.",
                                  confirmLabel: "Clear cache") {
                Task {
                    await TrackCache.shared.clear()
                    await ImageCache.shared.clear()
                    cacheBytes = await SettingsView.storedBytes()
                }
            }
            .disabled(cacheBytes == 0)
            .padding(.top, 32)
        }
    }
}

// MARK: - Last.fm

private struct LastFMSettingsPage: View {
    @Binding var titleHidden: Bool
    @Environment(LibraryStore.self) private var library
    @AppStorage("lastfmUsername") private var lastfmUsername = ""
    @AppStorage("lastfmEnabled") private var lastfmEnabled = false
    @State private var step: LastFMAuthStep = .idle
    @State private var token = ""
    @State private var isWorking = false
    @State private var error: String?
    @State private var disconnectFailed = false
    @State private var needsSignIn = false

    private var hasAccount: Bool { !lastfmUsername.isEmpty }
    private var isConnected: Bool { hasAccount && !needsSignIn }

    var body: some View {
        VStack(spacing: 0) {
            SettingsScroll(titleHidden: $titleHidden) {
                LunePageHeader(title: "Last.fm", subtitle: "Scrobble what you play, and see your listening stats in Lune.")
                    .luneTitleAnchor(isHidden: $titleHidden)
                    .padding(.bottom, 20)

                if disconnectFailed {
                    LuneErrorBox(title: "Last.fm didn't disconnect",
                                 message: "Lune couldn't remove your session from the Keychain, so your account is still here. Try again.")
                        .padding(.bottom, 16)
                }
                if isConnected {
                    LuneRowContent(name: lastfmUsername, detail: "Your Last.fm account", accessory: .none) {
                        LuneRowIcon(systemImage: "person.fill")
                    } trailing: {
                        LuneStatusChip(text: "Connected", kind: .accent)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    if let error {
                        LuneErrorBox(title: "Last.fm didn't connect", message: error)
                            .padding(.bottom, 16)
                    } else if needsSignIn, !disconnectFailed {
                        LuneErrorBox(title: "Sign in to Last.fm again",
                                     message: "Lune couldn't read your saved session, so it isn't scrobbling.")
                            .padding(.bottom, 16)
                    }
                    switch step {
                    case .idle:
                        Text("Lune opens Last.fm in your browser so you can approve it. Your Last.fm password never passes through Lune.")
                            .font(LuneFont.body)
                            .foregroundStyle(LuneColor.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    case .authorized:
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Approve Lune in your browser").font(LuneFont.name)
                            Text("When Last.fm says Lune has access, come back and finish connecting.")
                                .font(LuneFont.body)
                                .foregroundStyle(LuneColor.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    OldLoginNotes(secrets: [.lastfmSessionKey])
                }

                LuneSwitchRow(name: "Scrobble songs as they play",
                              detail: hasAccount ? nil : "Connect Last.fm first.",
                              isOn: $lastfmEnabled)
                    .disabled(!hasAccount)
                    .padding(.top, 12)

                if hasAccount {
                    LuneDestructiveButton(title: "Disconnect Last.fm",
                                          systemImage: "rectangle.portrait.and.arrow.right",
                                          confirmTitle: "Disconnect from Last.fm?",
                                          message: "Lune stops scrobbling and forgets your Last.fm session. You can connect again later.",
                                          confirmLabel: "Disconnect") {
                        Task {
                            let oldCopyLeft = await LastFMClient.shared.disconnect()
                            library.leftoverSecrets.removed(.lastfmSessionKey, oldCopyLeft: oldCopyLeft)
                            error = nil
                            disconnectFailed = oldCopyLeft == nil
                            guard !disconnectFailed else { return }
                            needsSignIn = false
                            step = .idle
                            token = ""
                        }
                    }
                    .padding(.top, 32)
                }
            }

            if !isConnected {
                LuneFooter {
                    VStack(spacing: 4) {
                        switch step {
                        case .idle:
                            Button { Task { await start() } } label: {
                                busyLabel(error == nil ? "Sign in with Last.fm" : "Try again")
                            }
                            .buttonStyle(LunePrimaryButtonStyle())
                            .keyboardShortcut(.defaultAction)
                            .disabled(isWorking)
                        case .authorized:
                            Button { Task { await finish() } } label: {
                                busyLabel("Finish connecting")
                            }
                            .buttonStyle(LunePrimaryButtonStyle())
                            .keyboardShortcut(.defaultAction)
                            .disabled(isWorking)
                            Button("Cancel") {
                                step = .idle
                                error = nil
                            }
                            .buttonStyle(LunePlainButtonStyle(muted: true))
                        }
                    }
                }
            }
        }
        .task { needsSignIn = await LastFMClient.shared.needsSignIn }
        #if DEBUG
        .onAppear {
            guard let scenario = SnapshotState.current else { return }
            step = scenario == .lastfmAuthorize ? .authorized : .idle
            error = scenario == .lastfmError ? "Couldn't reach Last.fm: The request timed out." : nil
        }
        #endif
    }

    /// The CTA's busy state: a spinner where the icon goes, the words stay.
    @ViewBuilder
    private func busyLabel(_ title: String) -> some View {
        HStack(spacing: 8) {
            if isWorking {
                ProgressView().controlSize(.small).tint(LuneColor.onPrimary)
            }
            Text(title)
        }
    }

    private func start() async {
        isWorking = true
        error = nil
        disconnectFailed = false
        do {
            token = try await LastFMClient.shared.getToken()
            await LastFMClient.shared.openAuthPage(token: token)
            step = .authorized
        } catch {
            self.error = "Couldn't reach Last.fm: \(error.localizedDescription)"
        }
        isWorking = false
    }

    private func finish() async {
        isWorking = true
        error = nil
        disconnectFailed = false
        do {
            try await LastFMClient.shared.getSession(token: token)
            library.leftoverSecrets.saved(.lastfmSessionKey)
            lastfmEnabled = true
            needsSignIn = await LastFMClient.shared.needsSignIn
            step = .idle
            token = ""
        } catch {
            self.error = "Last.fm sign-in didn't finish: \(error.localizedDescription)"
        }
        isWorking = false
    }
}

enum LastFMAuthStep {
    case idle
    case authorized
}
