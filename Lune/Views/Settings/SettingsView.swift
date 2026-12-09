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

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                serverTab.tabItem { Label("Server", systemImage: "server.rack") }
                playbackTab.tabItem { Label("Playback", systemImage: "speaker.wave.2") }
                cacheTab.tabItem { Label("Cache", systemImage: "internaldrive") }
                lastfmTab.tabItem { Label("Last.fm", systemImage: "dot.radiowaves.left.and.right") }
            }
            .frame(height: 340)

            HStack {
                Spacer()
                Button("About Lune") { openWindow(id: AboutWindow.id) }
                    .buttonStyle(.link)
                    .accessibilityHint("Opens the About Lune window")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .frame(width: 520)
        .onAppear { prefill() }
        .task { cacheBytes = await TrackCache.shared.totalBytes() }
        .certificateTrustPrompt($untrustedCertificate) {
            trustedHosts = ServerTrust.shared.trustedHosts
            Task { await testConnection() }
        }
    }

    private var serverTab: some View {
        Form {
            Section("Navidrome / Subsonic Server") {
                TextField("Local URL (optional)", text: $localURL, prompt: Text("http://192.168.1.100:4533"))
                    .textContentType(.URL)
                    .help("Local network address (used first when available)")

                TextField("Remote URL (optional)", text: $remoteURL, prompt: Text("https://music.example.com"))
                    .textContentType(.URL)
                    .help("Remote address (fallback if local unavailable)")

                TextField("Username", text: $username)

                Picker("Sign in with", selection: $signInMethod) {
                    Text("Password").tag(AuthMethod.password)
                    Text("API key").tag(AuthMethod.apiKey)
                }
                .pickerStyle(.segmented)

                switch signInMethod {
                case .password:
                    SecureField("Password", text: $password)
                case .apiKey:
                    SecureField("API key", text: $apiKey)
                        .help("An OpenSubsonic API key (Navidrome 0.65.0 and later). Lune sends it instead of your password.")
                }
            }

            if !trustedHosts.isEmpty {
                Section("Trusted Certificates") {
                    ForEach(trustedHosts, id: \.self) { host in
                        HStack {
                            Text(host)
                            Spacer()
                            Button("Forget") {
                                ServerTrust.shared.forget(host: host)
                                trustedHosts = ServerTrust.shared.trustedHosts
                            }
                        }
                    }
                }
            }

            HStack {
                Button("Test Connection") {
                    Task { await testConnection() }
                }
                .disabled(!canSubmit || isVerifying)

                if isVerifying { ProgressView().scaleEffect(0.6) }

                if !verifyMessage.isEmpty {
                    Label(verifyMessage, systemImage: verifySuccess ? "checkmark.circle" : "xmark.circle")
                        .foregroundStyle(verifySuccess ? .green : .red)
                        .font(.caption)
                }

                Spacer()

                Button("Save") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit || isVerifying)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var playbackTab: some View {
        Form {
            Section("Local Network Streaming") {
                Picker("Format", selection: Binding(
                    get: { UserDefaults.standard.string(forKey: "localFormat") ?? "" },
                    set: { UserDefaults.standard.set($0, forKey: "localFormat") }
                )) {
                    Text("Original").tag("")
                    Text("MP3").tag("mp3")
                    Text("AAC").tag("aac")
                    Text("FLAC").tag("flac")
                    Text("Opus").tag("opus")
                }

                Picker("Bitrate", selection: Binding(
                    get: { UserDefaults.standard.integer(forKey: "localBitrate") },
                    set: { UserDefaults.standard.set($0, forKey: "localBitrate") }
                )) {
                    Text("Original").tag(0)
                    Text("320 kbps").tag(320)
                    Text("256 kbps").tag(256)
                    Text("192 kbps").tag(192)
                    Text("128 kbps").tag(128)
                }
            }

            Section("Remote Streaming") {
                Picker("Format", selection: Binding(
                    get: { UserDefaults.standard.string(forKey: "remoteFormat") ?? "" },
                    set: { UserDefaults.standard.set($0, forKey: "remoteFormat") }
                )) {
                    Text("Original").tag("")
                    Text("MP3").tag("mp3")
                    Text("AAC").tag("aac")
                    Text("FLAC").tag("flac")
                    Text("Opus").tag("opus")
                }

                Picker("Bitrate", selection: Binding(
                    get: { UserDefaults.standard.integer(forKey: "remoteBitrate") },
                    set: { UserDefaults.standard.set($0, forKey: "remoteBitrate") }
                )) {
                    Text("Original").tag(0)
                    Text("320 kbps").tag(320)
                    Text("256 kbps").tag(256)
                    Text("192 kbps").tag(192)
                    Text("128 kbps").tag(128)
                }
            }

            Section("Other") {
                Toggle("Menu Bar Player", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: "menuBarEnabled") },
                    set: { UserDefaults.standard.set($0, forKey: "menuBarEnabled") }
                ))

                Toggle("Hide main window when entering PiP", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: "pipHidesMainWindow") },
                    set: { UserDefaults.standard.set($0, forKey: "pipHidesMainWindow") }
                ))
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var cacheTab: some View {
        Form {
            Picker("Cache Size Limit", selection: Binding(
                get: { UserDefaults.standard.object(forKey: "cacheSizeGB") as? Int ?? 2 },
                set: { UserDefaults.standard.set($0, forKey: "cacheSizeGB") }
            )) {
                Text("1 GB").tag(1)
                Text("2 GB").tag(2)
                Text("5 GB").tag(5)
                Text("10 GB").tag(10)
                Text("Unlimited").tag(0)
            }

            LabeledContent("Offline tracks", value: ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file))

            Button("Clear Cache", role: .destructive) {
                Task {
                    await TrackCache.shared.clear()
                    await ImageCache.shared.clear()
                    cacheBytes = await TrackCache.shared.totalBytes()
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private var lastfmTab: some View {
        Form {
            Section("Account") {
                if let username = UserDefaults.standard.string(forKey: "lastfmUsername"), !username.isEmpty {
                    Label("Connected as \(username)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)

                    Button("Disconnect", role: .destructive) {
                        Task {
                            await LastFMClient.shared.disconnect()
                            prefillLastFM()
                        }
                    }
                } else {
                    switch lastfmAuthStep {
                    case .idle:
                        Button("Sign in with Last.fm") {
                            Task { await startLastFMAuth() }
                        }
                        .disabled(lastfmIsAuthenticating)

                    case .authorized:
                        Button("I've authorized — Finish connecting") {
                            Task { await finishLastFMAuth() }
                        }
                        .disabled(lastfmIsAuthenticating)

                        Button("Cancel", role: .cancel) {
                            lastfmAuthStep = .idle
                        }
                    }

                    if lastfmIsAuthenticating {
                        ProgressView()
                    }
                    if let lastfmError {
                        Label(lastfmError, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            Section("Scrobbling") {
                Toggle("Enable scrobbling", isOn: Binding(
                    get: { UserDefaults.standard.bool(forKey: "lastfmEnabled") },
                    set: { UserDefaults.standard.set($0, forKey: "lastfmEnabled") }
                ))
                .disabled(UserDefaults.standard.string(forKey: "lastfmUsername")?.isEmpty != false)
            }
        }
        .formStyle(.grouped)
        .padding()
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
