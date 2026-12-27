import Foundation

// MARK: - Song Model

struct Song: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let albumId: String
    let duration: Int
    let trackNumber: Int?
    let discNumber: Int?
    let year: Int?
    let coverArtId: String?
    let contentType: String?
    let suffix: String?
    let transcodedSuffix: String?
    let transcodedContentType: String?
    let bitRate: Int?
    let size: Int64?
    var isStarred: Bool
    /// OpenSubsonic loudness tags. Nil when the server or the file has none.
    var replayGain: ReplayGain? = nil

    var formattedDuration: String {
        let m = duration / 60
        let s = duration % 60
        return String(format: "%d:%02d", m, s)
    }
}

/// Loudness data for a song: gains in dB, peaks as linear sample values (1.0 is full scale).
struct ReplayGain: Codable, Hashable {
    var trackGain: Double?
    var albumGain: Double?
    var trackPeak: Double?
    var albumPeak: Double?
}

/// The Volume levelling setting, stored in UserDefaults under `storageKey`.
enum ReplayGainMode: String, CaseIterable, Sendable {
    case off, track, album

    static let storageKey = "replayGainMode"

    /// What to multiply the volume by: 1 when off or untagged, and never above 1, because
    /// `AVPlayer.volume` can only turn a song down. When the wanted gain is missing, the other is used.
    func scale(for gain: ReplayGain?) -> Float {
        guard let gain else { return 1 }
        let decibels: Double?
        switch self {
        case .off: return 1
        case .track: decibels = gain.trackGain ?? gain.albumGain
        case .album: decibels = gain.albumGain ?? gain.trackGain
        }
        guard let decibels, decibels.isFinite else { return 1 }
        return Float(min(1, pow(10, decibels / 20)))
    }
}

struct Album: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let artist: String
    let artistId: String
    let coverArtId: String?
    let songCount: Int
    let duration: Int
    let year: Int?
    let genre: String?
    var isStarred: Bool
    var songs: [Song]
}

struct Artist: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let albumCount: Int
    let coverArtId: String?
    var albums: [Album]
}

struct Playlist: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let songCount: Int
    let duration: Int
    let coverArtId: String?
    var songs: [Song]
}

struct Genre: Identifiable, Codable, Hashable {
    let id: String
    var name: String { id }
    let songCount: Int
    let albumCount: Int
}

struct SearchResult: Codable {
    let artists: [Artist]
    let albums: [Album]
    let songs: [Song]
}

/// How the saved server is signed in to. A config saved before API keys existed has no value
/// and means `.password`.
enum AuthMethod: String, Codable, Sendable {
    case password
    case apiKey
}

struct ServerConfig: Codable {
    let localURL: String?      // Local network URL (e.g., http://192.168.1.100:4533)
    let remoteURL: String?     // Remote URL (e.g., https://music.example.com)
    let username: String
    // password or API key retrieved from Keychain separately
    let authMethod: AuthMethod?   // nil (every config saved before API keys) means password

    // For backwards compatibility, support old `url` field
    var url: String { localURL ?? remoteURL ?? "" }

    var signInMethod: AuthMethod { authMethod ?? .password }

    private enum CodingKeys: String, CodingKey {
        case localURL, remoteURL, username, authMethod
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        localURL = try container.decodeIfPresent(String.self, forKey: .localURL)
        remoteURL = try container.decodeIfPresent(String.self, forKey: .remoteURL)
        username = try container.decode(String.self, forKey: .username)
        // An unknown or malformed value (say, from a newer build) means password; it must
        // never make the whole saved server fail to load.
        let raw = (try? container.decodeIfPresent(String.self, forKey: .authMethod)) ?? nil
        authMethod = raw.flatMap(AuthMethod.init(rawValue:)) ?? (raw == nil ? nil : .password)
    }

    init(localURL: String? = nil, remoteURL: String? = nil, username: String, authMethod: AuthMethod? = nil) {
        self.localURL = localURL?.trimmingCharacters(in: .whitespaces).isEmpty == true ? nil : localURL
        self.remoteURL = remoteURL?.trimmingCharacters(in: .whitespaces).isEmpty == true ? nil : remoteURL
        self.username = username
        self.authMethod = authMethod
    }

    // Backwards compatibility: init with single url parameter
    init(url: String, username: String, authMethod: AuthMethod? = nil) {
        let trimmed = url.trimmingCharacters(in: .whitespaces)
        self.localURL = trimmed.isEmpty ? nil : trimmed
        self.remoteURL = nil
        self.username = username
        self.authMethod = authMethod
    }
}
