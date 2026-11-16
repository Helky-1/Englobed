import Foundation

public enum IPTVSourceKind: String, Codable, Sendable, Equatable {
    case xtream
    case m3u
}

/// Identifiants IPTV (Keychain côté app). Jamais loggés en clair.
public struct IPTVCredentials: Codable, Sendable, Equatable {
    public var kind: IPTVSourceKind
    /// Base Xtream (`http://host:port`), sans slash final.
    public var baseURL: String?
    public var username: String?
    public var password: String?
    /// URL playlist M3U (ou contenu déjà résolu côté client).
    public var playlistURL: String?
    /// Guide XMLTV (saisie manuelle ou détecté via `url-tvg` / `x-tvg-url`).
    public var epgURL: String?

    public init(
        kind: IPTVSourceKind,
        baseURL: String? = nil,
        username: String? = nil,
        password: String? = nil,
        playlistURL: String? = nil,
        epgURL: String? = nil
    ) {
        self.kind = kind
        self.baseURL = baseURL
        self.username = username
        self.password = password
        self.playlistURL = playlistURL
        self.epgURL = epgURL
    }

    public var isComplete: Bool {
        switch kind {
        case .xtream:
            return !(baseURL ?? "").isEmpty && !(username ?? "").isEmpty && !(password ?? "").isEmpty
        case .m3u:
            return !(playlistURL ?? "").isEmpty
        }
    }
}

public struct IPTVCategory: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct IPTVChannel: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var logoURL: URL?
    public var categoryId: String?
    public var groupTitle: String?
    /// URL de lecture directe (M3U) ; pour Xtream, construite à la demande.
    public var streamURL: URL?
    public var epgChannelId: String?

    public init(
        id: String,
        name: String,
        logoURL: URL? = nil,
        categoryId: String? = nil,
        groupTitle: String? = nil,
        streamURL: URL? = nil,
        epgChannelId: String? = nil
    ) {
        self.id = id
        self.name = name
        self.logoURL = logoURL
        self.categoryId = categoryId
        self.groupTitle = groupTitle
        self.streamURL = streamURL
        self.epgChannelId = epgChannelId
    }
}

public struct IPTVEPGEntry: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var channelId: String
    public var title: String
    public var start: Date
    public var end: Date
    public var summary: String?

    public init(id: String, channelId: String, title: String, start: Date, end: Date, summary: String? = nil) {
        self.id = id
        self.channelId = channelId
        self.title = title
        self.start = start
        self.end = end
        self.summary = summary
    }

    public func isAiring(at date: Date = Date()) -> Bool {
        date >= start && date < end
    }
}

public enum IPTVError: Error, LocalizedError, Sendable {
    case incompleteCredentials
    case invalidBaseURL
    case httpStatus(Int)
    case decoding
    case circuitOpen
    case emptyPlaylist

    public var errorDescription: String? {
        switch self {
        case .incompleteCredentials: return "Identifiants IPTV incomplets"
        case .invalidBaseURL: return "URL serveur Xtream invalide"
        case .httpStatus(let code): return "Erreur HTTP \(code)"
        case .decoding: return "Réponse IPTV illisible"
        case .circuitOpen: return "Serveur IPTV temporairement bloqué (anti-ban)"
        case .emptyPlaylist: return "Playlist M3U vide"
        }
    }
}
