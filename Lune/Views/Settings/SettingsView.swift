import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(LibraryStore.self) private var library
    @State private var localURL = ""
    @State private var remoteURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var apiKey = ""
    @State private var signInMethod: AuthMethod = .password
    @State private var isVerifying = false
    @State private var verifyMessage = ""
    @State private var verifySuccess = false
    @State private var untrustedCertificate: UntrustedCertificate?
    @State private var trustedHosts: [String] = []
    @State private var lastfmAuthStep: LastFMAuthStep = .idle
    @State private var lastfmToken = ""
    @State private var lastfmIsAuthenticating = false
    @State private var lastfmError: String?
    @State private var cacheBytes: Int64 = 0
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            serverTab.tabItem { Label("Server", systemImage: "server.rack") }.tag(0)
            playbackTab.tabItem { Label("Playback", systemImage: "speaker.wave.2") }.tag(1)
            cacheTab.tabItem { Label("Cache", systemImage: "internaldrive") }.tag(2)
            lastfmTab.tabItem { Label("Last.fm", systemImage: "dot.radiowaves.left.and.right") }.tag(3)
        }
        .frame(width: 560, height: 560)
        .background(LuneColor.ground)
        .onAppear {
            prefill()
            #if DEBUG
            if let scenario = SnapshotState.current {
                selectedTab = scenario.settingsTab
                password = "demo-password"
                cacheBytes = scenario == .cacheCleared ? 0 : 1_288_490_189
                trustedHosts = ["music.example.com"]
                // The Settings window outlives a scenario, so reset every field a scenario sets.
                verifyMessage = scenario == .serverOK ? "Connected" : ""
                verifySuccess = scenario == .serverOK
                lastfmAuthStep = scenario == .lastfmAuthorize ? .authorized : .idle
                lastfmError = scenario == .lastfmError ? "Couldn't reach Last.fm: The request timed out." : nil
            }
            #endif
        }
        .task {
            #if DEBUG
            if SnapshotMode.isActive { return }
            #endif
            cacheBytes = await TrackCache.shared.totalBytes()
        }
        .certificateTrustPrompt($untrustedCertificate) {
            trustedHosts = ServerTrust.shared.trustedHosts
            Task { await testConnection() }
        }
    }

    // MARK: Server

    private var serverTab: some View {
        SettingsPane(title: "Server",
                     subtitle: "Lune tries the local address first and falls back to the remote one.") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    LuneField(label: "Local address", note: "optional") {
                        TextField("", text: $localURL, prompt: Text("http://192.168.1.100:4533"))
                            .textContentType(.URL)
                    }
                    PlainHTTPNote(address: localURL)
                }
                VStack(alignment: .leading, spacing: 6) {
                    LuneField(label: "Remote address", note: "optional") {
                        TextField("", text: $remoteURL, prompt: Text("https://music.example.com"))
                            .textContentType(.URL)
                    }
                    PlainHTTPNote(address: remoteURL)
                }
                LuneField(label: "Username") {
                    TextField("", text: $username)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Sign in with").font(LuneFont.bodyStrong)
                    LuneSegmented(options: [("Password", AuthMethod.password), ("API key", AuthMethod.apiKey)],
                                  selection: $signInMethod)
                        .fixedSize()
                }

                switch signInMethod {
                case .password:
                    LuneField(label: "Password") { SecureField("", text: $password) }
                case .apiKey:
                    LuneField(label: "API key") { SecureField("", text: $apiKey) }
                    Text("An OpenSubsonic API key (Navidrome 0.65.0 and later). Lune sends it instead of your password.")
                        .font(LuneFont.meta)
                        .foregroundStyle(LuneColor.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !verifyMessage.isEmpty {
                    StatusLine(text: verifyMessage, isError: !verifySuccess)
                }
            }

            if !trustedHosts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Trusted certificates").font(LuneFont.section).accessibilityAddTraits(.isHeader)
                    Text("Lune accepts only the exact certificate you trusted for each server.")
                        .font(LuneFont.meta)
                        .foregroundStyle(LuneColor.inkMuted)
                    VStack(spacing: 0) {
                        ForEach(trustedHosts, id: \.self) { host in
                            TrustedHostRow(host: host) {
                                ServerTrust.shared.forget(host: host)
                                trustedHosts = ServerTrust.shared.trustedHosts
                            }
                        }
                    }
                }
                .padding(.top, 8)
            }
        } footer: {
            HStack(spacing: 16) {
                aboutLink
                Spacer()
                if isVerifying {
                    ProgressView().controlSize(.small).accessibilityLabel("Testing the connection")
                }
                Button("Test connection") {
                    Task { await testConnection() }
                }
                .buttonStyle(LunePlainButtonStyle())
                .disabled(!canSubmit || isVerifying)

                Button("Save") { save() }
                    .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                    .frame(width: 140)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit || isVerifying)
            }
        }
    }

    // MARK: Playback

    private var playbackTab: some View {
        SettingsPane(title: "Playback", subtitle: "Changes apply right away.") {
            VStack(alignment: .leading, spacing: 10) {
                Text("On your network").font(LuneFont.section).accessibilityAddTraits(.isHeader)
                SettingsRow(label: "Format") {
                    Picker("Format", selection: Binding(
                        get: { UserDefaults.standard.string(forKey: "localFormat") ?? "" },
                        set: { UserDefaults.standard.set($0, forKey: "localFormat") }
                    )) { formatOptions }
                }
                SettingsRow(label: "Bitrate") {
                    Picker("Bitrate", selection: Binding(
                        get: { UserDefaults.standard.integer(forKey: "localBitrate") },
                        set: { UserDefaults.standard.set($0, forKey: "localBitrate") }
                    )) { bitrateOptions }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Away from home").font(LuneFont.section).accessibilityAddTraits(.isHeader)
                SettingsRow(label: "Format") {
                    Picker("Format", selection: Binding(
                        get: { UserDefaults.standard.string(forKey: "remoteFormat") ?? "" },
                        set: { UserDefaults.standard.set($0, forKey: "remoteFormat") }
                    )) { formatOptions }
                }
                SettingsRow(label: "Bitrate") {
                    Picker("Bitrate", selection: Binding(
                        get: { UserDefaults.standard.integer(forKey: "remoteBitrate") },
                        set: { UserDefaults.standard.set($0, forKey: "remoteBitrate") }
                    )) { bitrateOptions }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Windows").font(LuneFont.section).accessibilityAddTraits(.isHeader)
                SettingsRow(label: "Menu bar player") {
                    Toggle("Menu bar player", isOn: Binding(
                        get: { UserDefaults.standard.bool(forKey: "menuBarEnabled") },
                        set: { UserDefaults.standard.set($0, forKey: "menuBarEnabled") }
                    ))
                }
                SettingsRow(label: "Hide the main window in picture in picture") {
                    Toggle("Hide the main window in picture in picture", isOn: Binding(
                        get: { UserDefaults.standard.bool(forKey: "pipHidesMainWindow") },
                        set: { UserDefaults.standard.set($0, forKey: "pipHidesMainWindow") }
                    ))
                }
            }
        } footer: {
            doneFooter
        }
    }

    @ViewBuilder
    private var formatOptions: some View {
        Text("Original").tag("")
        Text("MP3").tag("mp3")
        Text("AAC").tag("aac")
        Text("FLAC").tag("flac")
        Text("Opus").tag("opus")
    }

    @ViewBuilder
    private var bitrateOptions: some View {
        Text("Original").tag(0)
        Text("320 kbps").tag(320)
        Text("256 kbps").tag(256)
        Text("192 kbps").tag(192)
        Text("128 kbps").tag(128)
    }

    // MARK: Cache

    private var cacheTab: some View {
        SettingsPane(title: "Cache", subtitle: "Songs you've listened to are kept so they replay without the network.") {
            VStack(alignment: .leading, spacing: 4) {
                Text(ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file))
                    .font(LuneFont.numeral)
                    .monospacedDigit()
                Text("stored for offline listening")
                    .font(LuneFont.body)
                    .foregroundStyle(LuneColor.inkMuted)
            }
            .accessibilityElement(children: .combine)

            SettingsRow(label: "Size limit") {
                Picker("Size limit", selection: Binding(
                    get: { UserDefaults.standard.object(forKey: "cacheSizeGB") as? Int ?? 2 },
                    set: { UserDefaults.standard.set($0, forKey: "cacheSizeGB") }
                )) {
                    Text("1 GB").tag(1)
                    Text("2 GB").tag(2)
                    Text("5 GB").tag(5)
                    Text("10 GB").tag(10)
                    Text("Unlimited").tag(0)
                }
            }

            LuneDestructiveButton(title: "Clear cache",
                                  confirmTitle: "Clear the cache?",
                                  message: "Lune removes its offline songs and artwork. They download again when you play them.") {
                Task {
                    await TrackCache.shared.clear()
                    await ImageCache.shared.clear()
                    cacheBytes = await TrackCache.shared.totalBytes()
                }
            }
            .disabled(cacheBytes == 0)
            .padding(.top, 12)
        } footer: {
            doneFooter
        }
    }

    // MARK: Last.fm

    private var lastfmUsername: String? {
        let name = UserDefaults.standard.string(forKey: "lastfmUsername")
        return name?.isEmpty == false ? name : nil
    }

    private var lastfmTab: some View {
        SettingsPane(title: "Last.fm", subtitle: "Scrobble what you play, and see your listening stats in Lune.") {
            if let username = lastfmUsername {
                VStack(alignment: .leading, spacing: 4) {
                    Text(username).font(LuneFont.heading)
                    Text("Connected").font(LuneFont.body).foregroundStyle(LuneColor.inkMuted)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Connected as \(username)")
            } else {
                switch lastfmAuthStep {
                case .idle:
                    Text("Lune opens Last.fm in your browser so you can approve it. Your Last.fm password never passes through Lune.")
                        .font(LuneFont.body)
                        .foregroundStyle(LuneColor.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                case .authorized:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Approve Lune in your browser").font(LuneFont.section)
                        Text("When Last.fm says Lune has access, come back and finish connecting.")
                            .font(LuneFont.body)
                            .foregroundStyle(LuneColor.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let lastfmError {
                    StatusLine(text: lastfmError, isError: true)
                }
            }

            SettingsRow(label: "Scrobble songs as they play") {
                Toggle("Scrobble songs as they play", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: "lastfmEnabled") },
                    set: { UserDefaults.standard.set($0, forKey: "lastfmEnabled") }
                ))
                .disabled(lastfmUsername == nil)
            }

            if lastfmUsername != nil {
                LuneDestructiveButton(title: "Disconnect",
                                      confirmTitle: "Disconnect from Last.fm?",
                                      message: "Lune stops scrobbling and forgets your Last.fm session.") {
                    Task {
                        await LastFMClient.shared.disconnect()
                        prefillLastFM()
                    }
                }
                .padding(.top, 12)
            }
        } footer: {
            if lastfmUsername != nil {
                doneFooter
            } else {
                HStack(spacing: 16) {
                    aboutLink
                    Spacer()
                    if lastfmIsAuthenticating {
                        ProgressView().controlSize(.small).accessibilityLabel("Waiting for Last.fm")
                    }
                    switch lastfmAuthStep {
                    case .idle:
                        Button(lastfmError == nil ? "Sign in with Last.fm" : "Try again") {
                            Task { await startLastFMAuth() }
                        }
                        .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                        .keyboardShortcut(.defaultAction)
                        .disabled(lastfmIsAuthenticating)
                    case .authorized:
                        Button("Cancel") {
                            lastfmAuthStep = .idle
                            lastfmError = nil
                        }
                        .buttonStyle(LunePlainButtonStyle())
                        Button("Finish connecting") {
                            Task { await finishLastFMAuth() }
                        }
                        .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                        .keyboardShortcut(.defaultAction)
                        .disabled(lastfmIsAuthenticating)
                    }
                }
            }
        }
    }

    // MARK: Shared pieces

    private var aboutLink: some View {
        Button("About Lune") { openWindow(id: AboutWindow.id) }
            .buttonStyle(LunePlainButtonStyle(muted: true))
            .accessibilityHint("Opens the About Lune window")
    }

    /// Playback, cache and a connected Last.fm apply at once, so the footer only closes.
    private var doneFooter: some View {
        HStack {
            aboutLink
            Spacer()
            Button("Done") { NSApp.keyWindow?.performClose(nil) }
                .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                .frame(width: 140)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func prefill() {
        trustedHosts = ServerTrust.shared.trustedHosts
        if let config = library.serverConfig {
            localURL = config.localURL ?? ""
            remoteURL = config.remoteURL ?? ""
            username = config.username
        }
        if let config = library.serverConfig { signInMethod = config.signInMethod }
        prefillLastFM()
    }

    private func prefillLastFM() {
        lastfmAuthStep = .idle
        lastfmToken = ""
    }

    private var enteredCredential: SubsonicCredential {
        switch signInMethod {
        case .password: return .password(password)
        case .apiKey: return .apiKey(apiKey)
        }
    }

    private var canSubmit: Bool {
        guard !(localURL.isEmpty && remoteURL.isEmpty), !username.isEmpty else { return false }
        switch signInMethod {
        case .password: return !password.isEmpty
        case .apiKey: return !apiKey.isEmpty
        }
    }

    private func save() {
        let config = ServerConfig(localURL: localURL, remoteURL: remoteURL, username: username)
        do {
            try library.saveServerConfig(config, credential: enteredCredential)
            verifyMessage = "Saved"
            verifySuccess = true
        } catch {
            verifyMessage = "Couldn't save: \(error.localizedDescription)"
            verifySuccess = false
        }
    }

    private func testConnection() async {
        isVerifying = true
        verifyMessage = ""
        let config = ServerConfig(localURL: localURL, remoteURL: remoteURL, username: username)
        // The test points the shared client at whatever is typed here; put the saved server
        // back afterwards so closing Settings without saving doesn't leave bad credentials live.
        defer { library.restoreSavedServerConfig() }
        await SubsonicClient.shared.configure(config: config, credential: enteredCredential)
        do {
            try await SubsonicClient.shared.ping()
            verifyMessage = "Connected"
            verifySuccess = true
        } catch {
            if let cert = error as? UntrustedCertificate {
                untrustedCertificate = cert
            } else {
                verifyMessage = error.localizedDescription
                verifySuccess = false
            }
        }
        isVerifying = false
    }

    private func startLastFMAuth() async {
        lastfmIsAuthenticating = true
        lastfmError = nil
        do {
            lastfmToken = try await LastFMClient.shared.getToken()
            await LastFMClient.shared.openAuthPage(token: lastfmToken)
            lastfmAuthStep = .authorized
        } catch {
            lastfmError = "Couldn't reach Last.fm: \(error.localizedDescription)"
        }
        lastfmIsAuthenticating = false
    }

    private func finishLastFMAuth() async {
        lastfmIsAuthenticating = true
        lastfmError = nil
        do {
            try await LastFMClient.shared.getSession(token: lastfmToken)
            UserDefaults.standard.set(true, forKey: "lastfmEnabled")
            prefillLastFM()
        } catch {
            lastfmError = "Last.fm sign-in didn't finish: \(error.localizedDescription)"
        }
        lastfmIsAuthenticating = false
    }
}

enum LastFMAuthStep {
    case idle
    case authorized
}

// MARK: - Settings building blocks

/// One settings tab: a heading, the form, and the flow actions pinned at the bottom.
private struct SettingsPane<Content: View, Footer: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    LunePageHeader(title: title, subtitle: subtitle, size: LuneFont.heading)
                    content
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            LuneFooter { footer }
        }
        .background(LuneColor.ground)
    }
}

/// A label on the left and its control on the right.
private struct SettingsRow<Control: View>: View {
    let label: String
    @ViewBuilder var control: Control

    var body: some View {
        HStack {
            Text(label).font(LuneFont.body)
            Spacer(minLength: 16)
            control
                .labelsHidden()
                .fixedSize()
        }
        .frame(minHeight: 32)
    }
}

/// A result line under a form: an icon and words, so it never relies on colour alone.
private struct StatusLine: View {
    let text: String
    let isError: Bool

    var body: some View {
        Label(text, systemImage: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            .font(LuneFont.bodyStrong)
            .foregroundStyle(isError ? LuneColor.danger : LuneColor.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A pinned server certificate. The row only names it; forgetting it happens on the row's sheet,
/// so the list carries no inline actions (brand rule 1e.2).
private struct TrustedHostRow: View {
    let host: String
    let forget: () -> Void
    @State private var isShowingDetails = false

    var body: some View {
        Button { isShowingDetails = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill").foregroundStyle(LuneColor.inkMuted).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(host).font(LuneFont.bodyStrong)
                    Text("Pinned certificate").font(LuneFont.meta).foregroundStyle(LuneColor.inkMuted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LuneColor.inkMuted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityHint("Shows the pinned certificate")
        .sheet(isPresented: $isShowingDetails) {
            TrustedHostSheet(host: host) {
                forget()
                isShowingDetails = false
            }
        }
    }
}

private struct TrustedHostSheet: View {
    let host: String
    let forget: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 20) {
                LunePageHeader(title: host,
                               subtitle: "Lune trusts this server's certificate because you approved it.",
                               size: LuneFont.heading)
                Text("Lune connects to \(host) only while it presents this exact certificate. If you forget it, Lune asks again the next time the server presents a certificate macOS can't verify.")
                    .font(LuneFont.body)
                    .foregroundStyle(LuneColor.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                LuneDestructiveButton(title: "Forget certificate",
                                      confirmTitle: "Forget the certificate for \(host)?",
                                      message: "Lune stops trusting it until you approve it again.",
                                      action: forget)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            LuneFooter {
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                        .frame(width: 140)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .frame(width: 420, height: 340)
        .background(LuneColor.ground)
        .luneWindowStyle()
    }
}
