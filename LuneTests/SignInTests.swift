import Security
import XCTest

/// How requests are signed and what the user reads when a server refuses the sign-in.
final class SignInTests: XCTestCase {
    private func items(_ credential: SubsonicCredential) throws -> [String: String] {
        let builder = SubsonicURLBuilder(serverURL: "https://music.example.com", username: "listener",
                                         credential: credential)
        let url = try builder.buildURL(endpoint: "ping", params: [URLQueryItem(name: "id", value: "1")])
        XCTAssertEqual(url.path, "/rest/ping")
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(Set(query.map(\.name)).count, query.count, "a parameter is sent twice")
        return Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
    }

    /// The spec answers error 43 when `u` comes with `apiKey`.
    func testAPIKeyIsSentAlone() throws {
        let query = try items(.apiKey("key-1"))
        XCTAssertEqual(Set(query.keys), ["apiKey", "v", "c", "f", "id"])
        XCTAssertEqual(query["apiKey"], "key-1")
    }

    func testPasswordIsSentAsASaltedToken() throws {
        let query = try items(.password("secret"))
        XCTAssertEqual(Set(query.keys), ["u", "t", "s", "v", "c", "f", "id"])
        XCTAssertEqual(query["u"], "listener")
        XCTAssertEqual(query["t"]?.count, 32)
        XCTAssertFalse(query.values.contains("secret"))
    }

    func testRefusedSignInMessages() {
        func text(_ code: Int, endpoint: String = "ping", key: Bool) -> String? {
            APIError.fromServer(code: code, message: "server text", endpoint: endpoint, usedAPIKey: key).errorDescription
        }
        let noKeys = "This server doesn't support API key sign-in; use your password."
        XCTAssertEqual(text(40, key: false), "Wrong username or password.")
        XCTAssertEqual(text(44, key: true), "The API key isn't valid.")
        XCTAssertEqual(text(42, key: true), noKeys)
        // An older server ignores `apiKey` and asks for `u`.
        XCTAssertEqual(text(10, key: true), noKeys)
        XCTAssertEqual(text(10, endpoint: "getAlbum", key: true), "server text")
        XCTAssertEqual(text(10, key: false), "server text")
        XCTAssertEqual(text(70, key: true), "server text")
    }

    /// Configs saved before API keys existed, or by a newer build, keep loading.
    func testSavedConfigSignInMethod() throws {
        func method(_ json: String) throws -> AuthMethod {
            try JSONDecoder().decode(ServerConfig.self, from: Data(json.utf8)).signInMethod
        }
        XCTAssertEqual(try method(#"{"username":"a","localURL":"http://x"}"#), .password)
        XCTAssertEqual(try method(#"{"username":"a","authMethod":"apiKey"}"#), .apiKey)
        XCTAssertEqual(try method(#"{"username":"a","authMethod":"passkey"}"#), .password)
        XCTAssertEqual(try method(#"{"username":"a","authMethod":7}"#), .password)
    }

    @MainActor
    func testUnencryptedAddressWarning() {
        for address in ["http://192.168.1.10:4533", "HTTP://nas.local", "  http://music.example.com/ ", "http://[fe80::1]:4533"] {
            XCTAssertTrue(PlainHTTPNote.isUnencrypted(address), address)
        }
        for address in ["", "http://", "https://music.example.com", "http://localhost:4533", "http://127.0.0.1", "http://[::1]:4533", "192.168.1.10"] {
            XCTAssertFalse(PlainHTTPNote.isUnencrypted(address), address)
        }
    }

    /// The Server page fills its fields each time it appears, which must not undo unsaved edits.
    @MainActor
    func testServerDraftKeepsUnsavedEdits() {
        let saved = ServerConfig(localURL: "http://192.168.1.10:4533", username: "listener", authMethod: .apiKey)
        let draft = ServerDraft()
        draft.fillOnce(from: saved)
        XCTAssertEqual(draft.localURL, "http://192.168.1.10:4533")
        XCTAssertEqual(draft.signInMethod, .apiKey)
        draft.username = "edited"
        draft.fillOnce(from: saved)
        XCTAssertEqual(draft.username, "edited")
    }

    /// Last.fm's own refusal shows its words; anything else reads as a failed load.
    @MainActor
    func testLastFMFailureMessages() {
        let refused = LastFMLoadErrorView(error: LastFMError.apiError(code: 29, message: "Pro account needed")) {}
        XCTAssertEqual(refused.title, "Last.fm stats are unavailable right now")
        XCTAssertEqual(refused.detail, "Pro account needed")
        let offline = LastFMLoadErrorView(error: URLError(.notConnectedToInternet)) {}
        XCTAssertEqual(offline.title, "Couldn't load from Last.fm")
        XCTAssertFalse(offline.detail.isEmpty)
    }
}

/// A keychain in memory, with the refusals the real ones give. Unchecked because each test
/// uses it from one thread only.
private final class FakeKeychain: SecretBackend, @unchecked Sendable {
    var items: [StoredSecret: String] = [:]
    var failure: OSStatus?
    var losesWrites = false
    var garblesWrites = false
    /// What macOS does without the entitlement: reads find nothing, and every change fails.
    var lacksEntitlement = false
    private(set) var reads = 0

    private func check() throws {
        if let failure { throw KeychainError.unexpectedStatus(failure) }
    }
    private func checkChange() throws {
        try check()
        if lacksEntitlement { throw KeychainError.unexpectedStatus(errSecMissingEntitlement) }
    }
    func read(_ secret: StoredSecret) throws -> String? {
        reads += 1
        try check()
        return lacksEntitlement ? nil : items[secret]
    }
    func add(_ value: String, for secret: StoredSecret) throws {
        try checkChange()
        guard items[secret] == nil else { throw KeychainError.unexpectedStatus(errSecDuplicateItem) }
        if !losesWrites { items[secret] = garblesWrites ? value + "?" : value }
    }
    func update(_ value: String, for secret: StoredSecret) throws -> Bool {
        try checkChange()
        guard items[secret] != nil else { return false }
        items[secret] = value
        return true
    }
    func delete(_ secret: StoredSecret) throws {
        try checkChange()
        items[secret] = nil
    }
}

/// Moving the login from the login keychain to the data protection keychain.
final class SecretVaultTests: XCTestCase {
    private let suite = "SecretVaultTests-\(UUID().uuidString)"
    private var current = FakeKeychain()
    private var old = FakeKeychain()

    override func setUp() {
        current = FakeKeychain()
        old = FakeKeychain()
    }

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func makeVault() -> SecretVault { SecretVault(current: current, old: old) }
    private func makeDefaults() throws -> UserDefaults { try XCTUnwrap(UserDefaults(suiteName: suite)) }

    func testOldLoginIsCopiedAndKept() throws {
        let defaults = try makeDefaults()
        old.items[.serverPassword] = "secret"
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertEqual(current.items[.serverPassword], "secret")
        XCTAssertEqual(old.items[.serverPassword], "secret")
        // The next launch doesn't touch the old item, so macOS has nothing to ask about.
        let before = old.reads
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertEqual(old.reads, before)
    }

    func testRefusedOldLoginIsReportedAndAskedForOncePerLaunch() throws {
        let defaults = try makeDefaults()
        old.failure = errSecAuthFailed
        let vault = makeVault()
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .unreadable)
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .unreadable)
        XCTAssertEqual(old.reads, 1)
        // Signing in again fixes it, even though the old item still can't be changed.
        try vault.write("new", for: .serverPassword, defaults: defaults)
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .value("new"))
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("new"))
    }

    func testCopyThatDoesNotReadBackIsTriedAgain() throws {
        let defaults = try makeDefaults()
        old.items[.serverPassword] = "secret"
        current.losesWrites = true
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertThrowsError(try makeVault().write("new", for: .serverPassword, defaults: defaults))
        XCTAssertEqual(old.items[.serverPassword], "secret")
        current.losesWrites = false
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertEqual(current.items[.serverPassword], "secret")
    }

    func testGarbledCopyIsDroppedAndTriedAgain() throws {
        let defaults = try makeDefaults()
        old.items[.serverPassword] = "secret"
        current.garblesWrites = true
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertNil(current.items[.serverPassword])
        current.garblesWrites = false
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertEqual(current.items[.serverPassword], "secret")
    }

    func testLockedOldKeychainIsTriedAgain() throws {
        let defaults = try makeDefaults()
        old.items[.serverPassword] = "secret"
        old.failure = errSecInteractionNotAllowed
        let vault = makeVault()
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .unreadable)
        old.failure = nil
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .value("secret"))
    }

    func testNewLoginLeavesTheOldCopyAlone() throws {
        let defaults = try makeDefaults()
        old.items[.serverPassword] = "secret"
        try makeVault().write("new", for: .serverPassword, defaults: defaults)
        XCTAssertEqual(current.items[.serverPassword], "new")
        XCTAssertEqual(old.items[.serverPassword], "secret")
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("new"))
    }

    func testRemovedLoginDoesNotComeBackFromTheOldCopy() throws {
        let defaults = try makeDefaults()
        old.items[.lastfmSessionKey] = "session"
        old.failure = errSecInvalidOwnerEdit
        try makeVault().remove(.lastfmSessionKey, defaults: defaults)
        old.failure = nil
        XCTAssertEqual(old.items[.lastfmSessionKey], "session")
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .missing)
    }

    func testUnsignedBuildUsesTheLoginKeychain() throws {
        let defaults = try makeDefaults()
        current.failure = errSecMissingEntitlement
        let vault = makeVault()
        XCTAssertEqual(vault.read(.serverAPIKey, defaults: defaults), .missing)
        try vault.write("key", for: .serverAPIKey, defaults: defaults)
        XCTAssertEqual(old.items[.serverAPIKey], "key")
        XCTAssertEqual(vault.read(.serverAPIKey, defaults: defaults), .value("key"))
        try vault.remove(.serverAPIKey, defaults: defaults)
        XCTAssertEqual(vault.read(.serverAPIKey, defaults: defaults), .missing)
    }

    func testUnsignedBuildUsesALoginSavedAfterASignedBuildRemovedIt() throws {
        let defaults = try makeDefaults()
        try makeVault().write("first", for: .lastfmSessionKey, defaults: defaults)
        try makeVault().remove(.lastfmSessionKey, defaults: defaults)
        current.lacksEntitlement = true
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .missing)
        try makeVault().write("second", for: .lastfmSessionKey, defaults: defaults)
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .value("second"))
        XCTAssertEqual(old.items[.lastfmSessionKey], "second")
    }

    func testCurrentKeychainFailureIsNotMistakenForNoLogin() throws {
        let defaults = try makeDefaults()
        current.failure = errSecInteractionNotAllowed
        old.items[.serverPassword] = "outdated"
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .unreadable)
    }
}
