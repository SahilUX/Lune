import Security
import XCTest
import os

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
    /// Run just before and just after an item is deleted.
    var willDelete: (() -> Void)?
    var didDelete: (() -> Void)?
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
        willDelete?()
        try checkChange()
        items[secret] = nil
        didDelete?()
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
        XCTAssertTrue(try makeVault().remove(.lastfmSessionKey, defaults: defaults), "the old copy is reported")
        old.failure = nil
        XCTAssertEqual(old.items[.lastfmSessionKey], "session")
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .missing)
        XCTAssertFalse(try makeVault().remove(.lastfmSessionKey, defaults: defaults))
        XCTAssertNil(old.items[.lastfmSessionKey])
    }

    private func movedSecrets(_ defaults: UserDefaults) -> [String] {
        defaults.stringArray(forKey: "dataProtectionSecrets") ?? []
    }

    func testRemovalIsMarkedBeforeEitherCopyIsDeleted() throws {
        let defaults = try makeDefaults()
        current.items[.lastfmSessionKey] = "session"
        old.items[.lastfmSessionKey] = "session"
        var marks: [[String]] = []
        current.willDelete = { marks.append(self.movedSecrets(defaults)) }
        old.willDelete = { marks.append(self.movedSecrets(defaults)) }
        XCTAssertFalse(try makeVault().remove(.lastfmSessionKey, defaults: defaults))
        XCTAssertEqual(marks, [["lastfmSessionKey"], ["lastfmSessionKey"]])
    }

    /// Looks at what a new launch would find if Lune were killed before and after the first deletion.
    func testInterruptedRemovalDoesNotComeBackFromTheOldCopy() throws {
        let defaults = try makeDefaults()
        current.items[.serverPassword] = "secret"
        old.items[.serverPassword] = "secret"
        var found: [SecretRead] = []
        let relaunch = { found.append(self.makeVault().read(.serverPassword, defaults: defaults)) }
        current.willDelete = relaunch
        current.didDelete = {
            XCTAssertEqual(self.old.items[.serverPassword], "secret", "the old copy is still there")
            relaunch()
        }
        XCTAssertFalse(try makeVault().remove(.serverPassword, defaults: defaults))
        XCTAssertEqual(found, [.value("secret"), .missing])
        XCTAssertNil(current.items[.serverPassword])
    }

    func testFailedRemovalKeepsTheLoginReadable() throws {
        let defaults = try makeDefaults()
        // Only the old keychain has this one, and it isn't marked.
        old.items[.serverPassword] = "secret"
        // This one has been moved.
        try makeVault().write("session", for: .lastfmSessionKey, defaults: defaults)
        current.failure = errSecInteractionNotAllowed
        XCTAssertThrowsError(try makeVault().remove(.serverPassword, defaults: defaults))
        XCTAssertThrowsError(try makeVault().remove(.lastfmSessionKey, defaults: defaults))
        XCTAssertEqual(movedSecrets(defaults), ["lastfmSessionKey"])
        current.failure = nil
        XCTAssertEqual(old.items[.serverPassword], "secret")
        XCTAssertEqual(makeVault().read(.serverPassword, defaults: defaults), .value("secret"))
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .value("session"))
    }

    func testUnsignedRemovalLeavesNoMark() throws {
        let defaults = try makeDefaults()
        current.lacksEntitlement = true
        old.items[.serverAPIKey] = "key"
        old.failure = errSecInvalidOwnerEdit
        XCTAssertThrowsError(try makeVault().remove(.serverAPIKey, defaults: defaults))
        XCTAssertEqual(movedSecrets(defaults), [])
        old.failure = nil
        XCTAssertEqual(makeVault().read(.serverAPIKey, defaults: defaults), .value("key"))
        XCTAssertFalse(try makeVault().remove(.serverAPIKey, defaults: defaults))
        XCTAssertNil(old.items[.serverAPIKey])
        XCTAssertEqual(movedSecrets(defaults), [])
    }

    /// Removes the session as `LastFMClient.disconnect` does, without the real Keychain.
    private func disconnect(_ defaults: UserDefaults) {
        let oldCopyLeft = try? makeVault().remove(.lastfmSessionKey, defaults: defaults)
        LastFMClient.forgetAccount(oldCopyLeft: oldCopyLeft, defaults: defaults)
    }

    func testLastFMAccountStaysUntilItsSessionIsRemoved() throws {
        let defaults = try makeDefaults()
        defaults.set("listener", forKey: "lastfmUsername")
        defaults.set(true, forKey: "lastfmEnabled")
        current.items[.lastfmSessionKey] = "session"
        current.failure = errSecInteractionNotAllowed
        disconnect(defaults)
        XCTAssertEqual(defaults.string(forKey: "lastfmUsername"), "listener")
        XCTAssertTrue(defaults.bool(forKey: "lastfmEnabled"))
        current.failure = nil
        disconnect(defaults)
        XCTAssertNil(defaults.string(forKey: "lastfmUsername"))
        XCTAssertFalse(defaults.bool(forKey: "lastfmEnabled"))
        XCTAssertNil(current.items[.lastfmSessionKey])
    }

    func testLastFMAccountWithAnUnreadableSessionCanBeDisconnected() throws {
        let defaults = try makeDefaults()
        defaults.set("listener", forKey: "lastfmUsername")
        defaults.set(true, forKey: "lastfmEnabled")
        old.items[.lastfmSessionKey] = "session"
        old.failure = errSecAuthFailed
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .unreadable)
        disconnect(defaults)
        XCTAssertNil(defaults.string(forKey: "lastfmUsername"))
        XCTAssertFalse(defaults.bool(forKey: "lastfmEnabled"))
        XCTAssertEqual(makeVault().read(.lastfmSessionKey, defaults: defaults), .missing)
    }

    func testLeftoverIsKeptUntilItIsRemovedOrThatLoginIsSavedAgain() throws {
        let defaults = try makeDefaults()
        let vault = makeVault()
        var leftovers = LeftoverSecrets()
        func remove(_ secret: StoredSecret) {
            leftovers.removed(secret, oldCopyLeft: try? vault.remove(secret, defaults: defaults))
        }
        old.items = [.serverPassword: "secret", .serverAPIKey: "key"]
        old.failure = errSecInvalidOwnerEdit
        remove(.serverAPIKey)
        remove(.serverPassword)
        XCTAssertTrue(leftovers.contains(.serverAPIKey))
        XCTAssertTrue(leftovers.contains(.serverPassword))
        XCTAssertFalse(leftovers.contains(.lastfmSessionKey))

        try vault.write("new", for: .serverPassword, defaults: defaults)
        leftovers.saved(.serverPassword)
        XCTAssertFalse(leftovers.contains(.serverPassword))
        XCTAssertTrue(leftovers.contains(.serverAPIKey), "saving another kind of login clears only that kind")

        old.failure = nil
        current.failure = errSecInteractionNotAllowed
        remove(.serverAPIKey)
        XCTAssertTrue(leftovers.contains(.serverAPIKey), "the removal failed, so the copy is still there")
        current.failure = nil
        remove(.serverAPIKey)
        XCTAssertNil(old.items[.serverAPIKey])
        XCTAssertFalse(leftovers.contains(.serverAPIKey))
    }

    /// The names are those of the items that version 1.1 saved.
    func testLeftoverNoteNamesTheItem() {
        let names: [(StoredSecret, String, String)] = [
            (.serverPassword, "old password", "“Lune (serverPassword)”"),
            (.serverAPIKey, "old API key", "“Lune (serverAPIKey)”"),
            (.lastfmSessionKey, "old Last.fm session", "“Lune (lastfmSessionKey)”"),
        ]
        for (secret, login, item) in names {
            let note = LeftoverSecrets.note(for: secret)
            XCTAssertTrue(note.contains(login), note)
            XCTAssertTrue(note.contains(item), note)
        }
    }

    func testUnsignedBuildUsesTheLoginKeychain() throws {
        let defaults = try makeDefaults()
        current.lacksEntitlement = true
        let vault = makeVault()
        XCTAssertEqual(vault.read(.serverAPIKey, defaults: defaults), .missing)
        try vault.write("key", for: .serverAPIKey, defaults: defaults)
        XCTAssertEqual(old.items[.serverAPIKey], "key")
        XCTAssertEqual(vault.read(.serverAPIKey, defaults: defaults), .value("key"))
        XCTAssertFalse(try vault.remove(.serverAPIKey, defaults: defaults))
        XCTAssertEqual(vault.read(.serverAPIKey, defaults: defaults), .missing)
    }

    func testUnsignedBuildUsesALoginSavedAfterASignedBuildRemovedIt() throws {
        let defaults = try makeDefaults()
        try makeVault().write("first", for: .lastfmSessionKey, defaults: defaults)
        XCTAssertFalse(try makeVault().remove(.lastfmSessionKey, defaults: defaults))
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

/// A keychain in memory for several threads. The first read of `slowSecret` finds the item, then
/// waits for `finishSlowRead`, as a read does behind macOS's password prompt.
private final class SlowKeychain: SecretBackend {
    private let items: OSAllocatedUnfairLock<[StoredSecret: String]>
    private let slowSecret: OSAllocatedUnfairLock<StoredSecret?>
    let slowReadStarted = DispatchSemaphore(value: 0)
    let finishSlowRead = DispatchSemaphore(value: 0)

    init(_ items: [StoredSecret: String] = [:], slowSecret: StoredSecret? = nil) {
        self.items = OSAllocatedUnfairLock(initialState: items)
        self.slowSecret = OSAllocatedUnfairLock(initialState: slowSecret)
    }

    subscript(secret: StoredSecret) -> String? { items.withLock { $0[secret] } }

    func read(_ secret: StoredSecret) throws -> String? {
        let found = self[secret]
        let isSlow = slowSecret.withLock { slow in
            guard slow == secret else { return false }
            slow = nil
            return true
        }
        if isSlow {
            slowReadStarted.signal()
            finishSlowRead.wait()
        }
        return found
    }
    func add(_ value: String, for secret: StoredSecret) throws {
        try items.withLock {
            guard $0[secret] == nil else { throw KeychainError.unexpectedStatus(errSecDuplicateItem) }
            $0[secret] = value
        }
    }
    func update(_ value: String, for secret: StoredSecret) throws -> Bool {
        items.withLock {
            guard $0[secret] != nil else { return false }
            $0[secret] = value
            return true
        }
    }
    func delete(_ secret: StoredSecret) throws {
        items.withLock { $0[secret] = nil }
    }
}

/// Settings whose first write waits for `finishFirstWrite`. Unchecked because UserDefaults is
/// thread-safe and the added properties never change.
private final class SlowDefaults: UserDefaults, @unchecked Sendable {
    private let isFirstWrite = OSAllocatedUnfairLock(initialState: true)
    let firstWriteStarted = DispatchSemaphore(value: 0)
    let finishFirstWrite = DispatchSemaphore(value: 0)

    override func set(_ value: Any?, forKey defaultName: String) {
        let waits = isFirstWrite.withLock { first in
            defer { first = false }
            return first
        }
        if waits {
            firstWriteStarted.signal()
            finishFirstWrite.wait()
        }
        super.set(value, forKey: defaultName)
    }
}

/// Work on a thread of its own, whose result the test waits for.
private final class Background<Value: Sendable>: Sendable {
    private let outcome = OSAllocatedUnfairLock<Result<Value, any Error>?>(initialState: nil)
    private let finished = DispatchSemaphore(value: 0)

    init(_ work: @escaping @Sendable () throws -> Value) {
        let thread = Thread { [self] in
            let result = Result(catching: work)
            outcome.withLock { $0 = result }
            finished.signal()
        }
        thread.qualityOfService = .userInteractive  // As the test's own thread, which waits for it.
        thread.start()
    }

    /// Gives work that must be held up a moment to go wrong. Work that is held up never ends
    /// in that time, so this can't fail a correct vault.
    func isHeldUp() -> Bool {
        guard finished.wait(timeout: .now() + 0.2) == .success else { return true }
        finished.signal()
        return false
    }

    func value(file: StaticString = #filePath, line: UInt = #line) throws -> Value {
        XCTAssertEqual(finished.wait(timeout: .now() + 10), .success, "still running", file: file, line: line)
        return try XCTUnwrap(outcome.withLock { $0 }, file: file, line: line).get()
    }
}

/// The server login is used on the main thread and Last.fm's on another.
final class SecretVaultConcurrencyTests: XCTestCase {
    private let suite = "SecretVaultConcurrencyTests-\(UUID().uuidString)"
    private let current = SlowKeychain()

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func makeDefaults() throws -> SlowDefaults {
        let defaults = try XCTUnwrap(SlowDefaults(suiteName: suite))
        defaults.finishFirstWrite.signal()  // Not slow, unless a test takes this back.
        return defaults
    }

    func testTwoSecretsMovedAtOnceAreBothMarked() throws {
        let defaults = try makeDefaults()
        defaults.finishFirstWrite.wait()
        let old = SlowKeychain([.serverPassword: "secret", .lastfmSessionKey: "session"])
        let vault = SecretVault(current: current, old: old)

        let password = Background { vault.read(.serverPassword, defaults: defaults) }
        defaults.firstWriteStarted.wait()
        let session = Background { vault.read(.lastfmSessionKey, defaults: defaults) }
        XCTAssertTrue(session.isHeldUp(), "both changed the shared list at once")
        defaults.finishFirstWrite.signal()

        XCTAssertEqual(try password.value(), .value("secret"))
        XCTAssertEqual(try session.value(), .value("session"))
        XCTAssertEqual(defaults.stringArray(forKey: "dataProtectionSecrets"), ["lastfmSessionKey", "serverPassword"])
    }

    func testRemovalDuringASlowOldReadIsNotUndone() throws {
        let defaults = try makeDefaults()
        let old = SlowKeychain([.serverPassword: "secret"], slowSecret: .serverPassword)
        let vault = SecretVault(current: current, old: old)

        let reader = Background { vault.read(.serverPassword, defaults: defaults) }
        old.slowReadStarted.wait()
        let removal = Background { try vault.remove(.serverPassword, defaults: defaults) }
        XCTAssertTrue(removal.isHeldUp(), "removed while a read was copying")
        old.finishSlowRead.signal()

        XCTAssertEqual(try reader.value(), .value("secret"), "read before the removal")
        XCTAssertFalse(try removal.value())
        XCTAssertNil(current[.serverPassword])
        XCTAssertNil(old[.serverPassword])
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .missing)
    }

    func testNewLoginDuringASlowOldReadWins() throws {
        let defaults = try makeDefaults()
        let old = SlowKeychain([.serverPassword: "secret"], slowSecret: .serverPassword)
        let vault = SecretVault(current: current, old: old)

        let reader = Background { vault.read(.serverPassword, defaults: defaults) }
        old.slowReadStarted.wait()
        let login = Background { try vault.write("new", for: .serverPassword, defaults: defaults) }
        XCTAssertTrue(login.isHeldUp(), "saved while a read was copying")
        old.finishSlowRead.signal()

        XCTAssertEqual(try reader.value(), .value("secret"), "read before the new login")
        try login.value()
        XCTAssertEqual(current[.serverPassword], "new")
        XCTAssertEqual(vault.read(.serverPassword, defaults: defaults), .value("new"))
    }

    func testSlowOldReadDoesNotHoldUpOtherSecrets() throws {
        let defaults = try makeDefaults()
        let old = SlowKeychain([.serverPassword: "secret", .lastfmSessionKey: "session"], slowSecret: .lastfmSessionKey)
        let vault = SecretVault(current: current, old: old)

        let session = Background { vault.read(.lastfmSessionKey, defaults: defaults) }
        old.slowReadStarted.wait()
        let password = Background { vault.read(.serverPassword, defaults: defaults) }
        XCTAssertEqual(try password.value(), .value("secret"))
        old.finishSlowRead.signal()
        XCTAssertEqual(try session.value(), .value("session"))
    }
}
