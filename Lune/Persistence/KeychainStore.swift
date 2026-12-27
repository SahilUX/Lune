import Foundation
import Security
import os

/// Secrets Lune keeps in the Keychain. The raw value is the Keychain account
/// name and also the legacy UserDefaults key the secret used to live under.
enum StoredSecret: String, CaseIterable, Sendable {
    case serverPassword
    case serverAPIKey
    case lastfmSessionKey

    /// The item's name in Keychain Access. Versions up to 1.1 use the same one.
    var itemLabel: String { "Lune (\(rawValue))" }
}

/// Removed secrets whose old copy macOS kept in the login keychain, so Settings can name them.
struct LeftoverSecrets: Equatable, Sendable {
    private var secrets: Set<StoredSecret> = []

    func contains(_ secret: StoredSecret) -> Bool { secrets.contains(secret) }

    /// `oldCopyLeft` is nil when the removal failed, which changes nothing.
    mutating func removed(_ secret: StoredSecret, oldCopyLeft: Bool?) {
        switch oldCopyLeft {
        case true?: secrets.insert(secret)
        case false?: secrets.remove(secret)
        case nil: break
        }
    }

    /// Lune uses a login of this kind again, so the note about the old one no longer applies.
    mutating func saved(_ secret: StoredSecret) { secrets.remove(secret) }

    static func note(for secret: StoredSecret) -> String {
        let name = switch secret {
        case .serverPassword: "password"
        case .serverAPIKey: "API key"
        case .lastfmSessionKey: "Last.fm session"
        }
        return "Lune no longer uses your old \(name), but macOS kept a copy. To remove it, delete “\(secret.itemLabel)” from the login keychain in Keychain Access."
    }
}

enum KeychainError: LocalizedError, CustomStringConvertible {
    case unexpectedStatus(OSStatus)
    case readBackMismatch

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
            return "The Keychain refused the change (\(message))."
        case .readBackMismatch:
            return "The Keychain didn't keep the value that was written."
        }
    }

    var description: String {
        switch self {
        case .unexpectedStatus(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "unknown"
            return "Keychain error \(status): \(message)"
        case .readBackMismatch:
            return "Keychain read-back did not match the written value"
        }
    }

    /// The build has no keychain access group, as when it is built without signing.
    var isMissingEntitlement: Bool {
        if case .unexpectedStatus(errSecMissingEntitlement) = self { return true }
        return false
    }

    /// The user, or macOS for them, said no. Other failures, such as a locked keychain, can pass.
    var isRefusal: Bool {
        switch self {
        case .unexpectedStatus(errSecAuthFailed), .unexpectedStatus(errSecUserCanceled): true
        default: false
        }
    }

    var isDuplicate: Bool {
        if case .unexpectedStatus(errSecDuplicateItem) = self { return true }
        return false
    }
}

/// What a read found. `unreadable` is not `missing`: something is saved, but macOS or the
/// user refused it, so the user has to sign in again.
enum SecretRead: Equatable, Sendable {
    case value(String)
    case missing
    case unreadable
}

/// A place that holds secrets. Tests use one in memory.
protocol SecretBackend: Sendable {
    /// Nil when there is no item.
    func read(_ secret: StoredSecret) throws -> String?
    func add(_ value: String, for secret: StoredSecret) throws
    /// False when there is no item to update.
    func update(_ value: String, for secret: StoredSecret) throws -> Bool
    /// Does nothing when there is no item.
    func delete(_ secret: StoredSecret) throws
}

extension SecretBackend {
    func write(_ value: String, for secret: StoredSecret) throws {
        if try !update(value, for: secret) { try add(value, for: secret) }
    }
}

/// Generic-password items, service `com.sahil.lune`, one account per secret.
struct KeychainBackend: SecretBackend {
    /// True for the data protection keychain, where access follows the team and app ID in the
    /// `keychain-access-groups` entitlement. False for the file-based login keychain, where it
    /// follows the signature of the build that created the item.
    let usesDataProtection: Bool

    private func query(_ secret: StoredSecret) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: KeychainStore.service,
            kSecAttrAccount as String: secret.rawValue,
            // Without this key, macOS searches both keychains.
            kSecUseDataProtectionKeychain as String: usesDataProtection,
        ]
    }

    func read(_ secret: StoredSecret) throws -> String? {
        var query = query(secret)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw KeychainError.unexpectedStatus(errSecDecode)
        }
        return value
    }

    func add(_ value: String, for secret: StoredSecret) throws {
        var item = query(secret)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrLabel as String] = secret.itemLabel
        // Music keeps playing while the Mac is locked.
        if usesDataProtection { item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock }
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
    }

    func update(_ value: String, for secret: StoredSecret) throws -> Bool {
        let change = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(query(secret) as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound { return false }
        guard status == errSecSuccess else { throw KeychainError.unexpectedStatus(status) }
        return true
    }

    func delete(_ secret: StoredSecret) throws {
        let status = SecItemDelete(query(secret) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

/// One lock per secret, so macOS's password prompt for one doesn't hold up the others.
private struct SecretLocks: Sendable {
    private let serverPassword = NSLock()
    private let serverAPIKey = NSLock()
    private let lastfmSessionKey = NSLock()

    subscript(secret: StoredSecret) -> NSLock {
        switch secret {
        case .serverPassword: serverPassword
        case .serverAPIKey: serverAPIKey
        case .lastfmSessionKey: lastfmSessionKey
        }
    }
}

/// Keeps secrets in the data protection keychain and brings over the ones that versions up to
/// 1.1 saved in the login keychain. A copied item stays in the login keychain, so an older
/// Lune still works. A build without a keychain access group uses the login keychain only.
struct SecretVault: Sendable {
    let current: any SecretBackend
    let old: any SecretBackend
    /// Old items macOS refused. Asking again would show its password prompt again, so each
    /// is tried once per launch.
    private let refused = OSAllocatedUnfairLock(initialState: Set<StoredSecret>())
    /// Held for a whole read, write or removal, so a slow read of the old item can't undo a change
    /// made meanwhile. Not recursive: `read`, `write` and `remove` must not call each other.
    private let locks = SecretLocks()
    /// Guards changes to the `movedKey` array, which all secrets share. Taken inside a secret's lock.
    private static let movedLock = NSLock()
    private static let log = Logger(subsystem: "com.sahil.lune", category: "Keychain")
    private static let movedKey = "dataProtectionSecrets"

    init(current: any SecretBackend, old: any SecretBackend) {
        self.current = current
        self.old = old
    }

    func read(_ secret: StoredSecret, defaults: UserDefaults) -> SecretRead {
        let lock = locks[secret]
        lock.lock()
        defer { lock.unlock() }
        do {
            if let value = try current.read(secret) { return .value(value) }
        } catch let error as KeychainError where error.isMissingEntitlement {
            return readOld(secret)
        } catch {
            Self.log.error("Read of \(secret.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return .unreadable
        }
        // Without this, a secret the user removed would come back from its old copy.
        guard !isMoved(secret, defaults) else { return .missing }
        let found = readOld(secret)
        if case .value(let value) = found { copy(value, for: secret, defaults: defaults) }
        return found
    }

    func write(_ value: String, for secret: StoredSecret, defaults: UserDefaults) throws {
        let lock = locks[secret]
        lock.lock()
        defer { lock.unlock() }
        do {
            try current.write(value, for: secret)
        } catch let error as KeychainError where error.isMissingEntitlement {
            try old.write(value, for: secret)
            _ = refused.withLock { $0.remove(secret) }
            // Without the entitlement a read says "not found" instead of failing. A mark left by
            // a signed build would then hide the item just written.
            unmarkMoved(secret, defaults)
            return
        }
        guard try current.read(secret) == value else { throw KeychainError.readBackMismatch }
        // The old item stays as it is. An older Lune has its own settings outside the sandbox, so
        // a new secret there could go to a server it isn't for.
        markMoved(secret, defaults)
    }

    /// The user removed the secret (or it belongs to another server), so the old copy goes too.
    /// True when macOS didn't let Lune delete the old copy. Lune no longer uses that copy, but it is
    /// still in the login keychain.
    func remove(_ secret: StoredSecret, defaults: UserDefaults) throws -> Bool {
        let lock = locks[secret]
        lock.lock()
        defer { lock.unlock() }
        // Marked first: if Lune is killed between the two deletions, the next launch would otherwise
        // copy the old item back. The mark never hides a current item, which `read` tries first.
        let wasMoved = isMoved(secret, defaults)
        markMoved(secret, defaults)
        do {
            try current.delete(secret)
        } catch {
            // Nothing was removed, so a secret that only the old keychain has must stay readable.
            if !wasMoved { unmarkMoved(secret, defaults) }
            guard let error = error as? KeychainError, error.isMissingEntitlement else { throw error }
            try old.delete(secret)
            return false
        }
        do {
            try old.delete(secret)
            return false
        } catch {
            Self.log.error("Couldn't remove the old \(secret.rawValue, privacy: .public): \(String(describing: error), privacy: .public)")
            return true
        }
    }

    // MARK: - Old items

    private func readOld(_ secret: StoredSecret) -> SecretRead {
        guard !refused.withLock({ $0.contains(secret) }) else { return .unreadable }
        do {
            guard let value = try old.read(secret) else { return .missing }
            return .value(value)
        } catch {
            if let error = error as? KeychainError, error.isRefusal {
                _ = refused.withLock { $0.insert(secret) }
            }
            Self.log.error("Read of the old \(secret.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return .unreadable
        }
    }

    /// Counts as moved only once the copy reads back. Until then the old item is used, and the
    /// next read tries again.
    private func copy(_ value: String, for secret: StoredSecret, defaults: UserDefaults) {
        do {
            var expected: String? = value
            do {
                try current.add(value, for: secret)
            } catch let error as KeychainError where error.isDuplicate {
                expected = nil  // Written since the read above, so it is newer than the old item.
            }
            guard let copied = try current.read(secret) else { throw KeychainError.readBackMismatch }
            if let expected, copied != expected {
                // Left there, the next read would use it instead of the old item.
                try current.delete(secret)
                throw KeychainError.readBackMismatch
            }
            markMoved(secret, defaults)
        } catch {
            Self.log.error("Couldn't copy \(secret.rawValue, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    private func isMoved(_ secret: StoredSecret, _ defaults: UserDefaults) -> Bool {
        defaults.stringArray(forKey: Self.movedKey)?.contains(secret.rawValue) ?? false
    }

    private func unmarkMoved(_ secret: StoredSecret, _ defaults: UserDefaults) {
        Self.movedLock.lock()
        defer { Self.movedLock.unlock() }
        let moved = defaults.stringArray(forKey: Self.movedKey) ?? []
        guard moved.contains(secret.rawValue) else { return }
        defaults.set(moved.filter { $0 != secret.rawValue }, forKey: Self.movedKey)
    }

    private func markMoved(_ secret: StoredSecret, _ defaults: UserDefaults) {
        Self.movedLock.lock()
        defer { Self.movedLock.unlock() }
        let moved = Set(defaults.stringArray(forKey: Self.movedKey) ?? [])
        guard !moved.contains(secret.rawValue) else { return }
        defaults.set(moved.union([secret.rawValue]).sorted(), forKey: Self.movedKey)
    }
}

/// The app's secrets.
enum KeychainStore {
    static let service = "com.sahil.lune"
    private static let log = Logger(subsystem: "com.sahil.lune", category: "Keychain")
    private static let vault = SecretVault(current: KeychainBackend(usesDataProtection: true),
                                           old: KeychainBackend(usesDataProtection: false))

    static func read(_ secret: StoredSecret, defaults: UserDefaults = .standard) -> SecretRead {
        #if DEBUG
        if SnapshotMode.isActive { return .missing }  // demo screenshots never touch the Keychain
        #endif
        return vault.read(secret, defaults: defaults)
    }

    /// Returns nil when the item is missing or can't be read.
    static func get(_ secret: StoredSecret, defaults: UserDefaults = .standard) -> String? {
        guard case .value(let value) = read(secret, defaults: defaults) else { return nil }
        return value
    }

    static func set(_ value: String, for secret: StoredSecret, defaults: UserDefaults = .standard) throws {
        #if DEBUG
        if SnapshotMode.isActive { return }
        #endif
        try vault.write(value, for: secret, defaults: defaults)
    }

    /// True when an older copy is still in the login keychain, see `SecretVault.remove`.
    static func delete(_ secret: StoredSecret, defaults: UserDefaults = .standard) throws -> Bool {
        #if DEBUG
        if SnapshotMode.isActive { return false }
        #endif
        return try vault.remove(secret, defaults: defaults)
    }

    /// Moves any secret still in UserDefaults into the Keychain. The
    /// UserDefaults copy is removed only after the Keychain write succeeds and
    /// reads back the same value, so a failed write leaves the login intact.
    /// Safe to run on every launch: it does nothing once the defaults are clean.
    static func migrateFromUserDefaults(_ defaults: UserDefaults = .standard) {
        for secret in StoredSecret.allCases {
            guard let legacy = defaults.string(forKey: secret.rawValue) else { continue }
            if legacy.isEmpty {
                defaults.removeObject(forKey: secret.rawValue)
                continue
            }
            do {
                // A defaults value can only be newer than the Keychain one
                // (an older build wrote it), so it wins.
                if get(secret, defaults: defaults) != legacy {
                    try set(legacy, for: secret, defaults: defaults)
                }
                guard get(secret, defaults: defaults) == legacy else { throw KeychainError.readBackMismatch }
                defaults.removeObject(forKey: secret.rawValue)
                log.info("Migrated \(secret.rawValue, privacy: .public) to the Keychain")
            } catch {
                log.error("Keeping \(secret.rawValue, privacy: .public) in UserDefaults: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Keychain value, falling back to a UserDefaults copy that migration
    /// couldn't move yet.
    static func value(for secret: StoredSecret, defaults: UserDefaults = .standard) -> String? {
        get(secret, defaults: defaults) ?? defaults.string(forKey: secret.rawValue)
    }

    /// Stores a new value (or removes it when nil) and clears any legacy
    /// UserDefaults copy once the Keychain holds it. True when a removal left an older copy in the
    /// login keychain, nil when the change failed.
    static func store(_ value: String?, for secret: StoredSecret, defaults: UserDefaults = .standard) -> Bool? {
        do {
            var oldCopyLeft = false
            if let value, !value.isEmpty {
                try set(value, for: secret, defaults: defaults)
            } else {
                oldCopyLeft = try delete(secret, defaults: defaults)
            }
            defaults.removeObject(forKey: secret.rawValue)
            return oldCopyLeft
        } catch {
            log.error("Couldn't save \(secret.rawValue, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
