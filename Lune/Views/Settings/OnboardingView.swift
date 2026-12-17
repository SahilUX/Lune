import AppKit
import SwiftUI

struct OnboardingView: View {
    @Environment(LibraryStore.self) private var library
    @State private var serverURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var apiKey = ""
    @State private var signInMethod: AuthMethod = .password
    @State private var isConnecting = false
    @State private var error = ""
    @State private var untrustedCertificate: UntrustedCertificate?

    var body: some View {
        VStack(spacing: 0) {
            // Empty: the title bar is hidden, so this bar is the window's drag area.
            LuneTopBar()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        LuneAppIconTile(size: 96)
                            .padding(.bottom, 4)
                        LunePageHeader(title: "Connect to your server",
                                       subtitle: "Lune plays your music from Navidrome or any Subsonic server.")
                    }

                    if !error.isEmpty {
                        LuneErrorBox(title: "Couldn't connect", message: error)
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            LuneField(label: "Server address") {
                                TextField("", text: $serverURL, prompt: Text("https://music.example.com"))
                                    .textContentType(.URL)
                            }
                            PlainHTTPNote(address: serverURL)
                        }
                        LuneField(label: "Username") {
                            TextField("", text: $username)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sign in with").font(LuneFont.label)
                            LuneSegmented(options: [("Password", AuthMethod.password), ("API key", AuthMethod.apiKey)],
                                          selection: $signInMethod)
                        }
                        switch signInMethod {
                        case .password:
                            LuneField(label: "Password") { SecureField("", text: $password) }
                        case .apiKey:
                            LuneField(label: "API key") { SecureField("", text: $apiKey) }
                            Text("An OpenSubsonic API key (Navidrome 0.65.0 and later). Lune sends it instead of your password.")
                                .font(LuneFont.detail)
                                .foregroundStyle(LuneColor.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .disabled(isConnecting)
                .frame(maxWidth: 420, alignment: .leading)
                .padding(.horizontal, LuneMetric.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }

            LuneFooter {
                Button {
                    if !isConnecting { Task { await connect() } }
                } label: {
                    Label {
                        Text("Connect")
                    } icon: {
                        if isConnecting {
                            ProgressView().controlSize(.small).tint(LuneColor.onPrimary)
                        } else {
                            Image(systemName: "arrow.right")
                        }
                    }
                }
                .buttonStyle(LunePrimaryButtonStyle(fullWidth: true))
                .keyboardShortcut(.defaultAction)
                .disabled(serverURL.isEmpty || username.isEmpty || enteredSecret.isEmpty)
                .accessibilityValue(isConnecting ? "Connecting" : "")
            }
        }
        .frame(minWidth: 500, minHeight: 400)
        .background(LuneColor.ground)
        .certificateTrustPrompt($untrustedCertificate) {
            Task { await connect() }
        }
        #if DEBUG
        .task {
            guard let scenario = SnapshotState.current else { return }
            serverURL = "https://music.example.com"
            username = "demo-listener"
            password = "demo-password"
            isConnecting = scenario == .connecting
            if scenario == .connectError { error = "Couldn't reach the server. Check the address and try again." }
            if scenario == .certificate || scenario == .certificateChanged {
                try? await Task.sleep(for: .milliseconds(300))
                let fixture = SnapshotFixtures.certificate
                untrustedCertificate = UntrustedCertificate(host: fixture.host, fingerprint: fixture.fingerprint,
                                                            changed: scenario == .certificateChanged)
            }
        }
        #endif
    }

    private var enteredSecret: String { signInMethod == .apiKey ? apiKey : password }

    private func connect() async {
        isConnecting = true
        error = ""
        let config = ServerConfig(url: serverURL, username: username)
        let credential: SubsonicCredential = signInMethod == .apiKey ? .apiKey(apiKey) : .password(password)
        await SubsonicClient.shared.configure(config: config, credential: credential)
        do {
            try await SubsonicClient.shared.ping()
            try library.saveServerConfig(config, credential: credential)
            await library.loadLibrary()
        } catch let e {
            if let cert = e as? UntrustedCertificate {
                untrustedCertificate = cert
            } else {
                error = e.localizedDescription
            }
        }
        isConnecting = false
    }
}
