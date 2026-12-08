import Foundation

public enum IPTVSourceKind: String, Codable, Sendable, Equatable {
    case xtream
    case m3u
}

/// Infos compte Xtream exposées en UI (pas de secrets).
public struct IPTVAccountStatus: Sendable, Equatable, Codable {
    public var maxConnections: Int
    public var activeConnections: Int?
    public var status: String?
    /// `exp_date` Unix ; `nil` = inconnu / illimité / M3U.
    public var expiresAt: Date?

    public init(
        maxConnections: Int = 1,
        activeConnections: Int? = nil,
        status: String? = nil,
        expiresAt: Date? = nil
    ) {
        self.maxConnections = max(1, maxConnections)
        self.activeConnections = activeConnections
        self.status = status
        self.expiresAt = expiresAt
    }

    /// Parse `user_info` Xtream (`max_connections`, `exp_date`, `status`, `active_cons`).
    public static func fromXtreamUserInfo(
        maxConnectionsRaw: String?,
        activeConnectionsRaw: String?,
        status: String?,
        expDateRaw: String?
    ) -> IPTVAccountStatus {
        let maxConn = Int(maxConnectionsRaw ?? "") ?? 1
        let active = Int(activeConnectionsRaw ?? "")
        let expires: Date? = {
            guard let raw = expDateRaw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty,
                  raw != "0",
                  let ts = TimeInterval(raw),
                  ts > 0 else { return nil }
            return Date(timeIntervalSince1970: ts)
        }()
        let trimmedStatus = status?.trimmingCharacters(in: .whitespacesAndNewlines)
        return IPTVAccountStatus(
            maxConnections: maxConn,
            activeConnections: active,
            status: (trimmedStatus?.isEmpty == false) ? trimmedStatus : nil,
            expiresAt: expires
        )
    }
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
    /// Portails Xtream de secours (DNS / miroirs), sans slash final.
    public var alternateBaseURLs: [String]

    public init(
        kind: IPTVSourceKind,
        baseURL: String? = nil,
        username: String? = nil,
        password: String? = nil,
        playlistURL: String? = nil,
        epgURL: String? = nil,
        alternateBaseURLs: [String] = []
    ) {
        self.kind = kind
        self.baseURL = baseURL
        self.username = username
        self.password = password
        self.playlistURL = playlistURL
        self.epgURL = epgURL
        self.alternateBaseURLs = alternateBaseURLs
    }

    /// Primaire + secours, URLs normalisées uniques (ordre conservé).
    public func resolvedPortalURLs() -> [URL] {
        var seen = Set<String>()
        var out: [URL] = []
        let candidates = [baseURL].compactMap { $0 } + alternateBaseURLs
        for raw in candidates {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  var components = URLComponents(string: trimmed) else { continue }
            if components.scheme == nil { components.scheme = "http" }
            guard let url = components.url else { continue }
            let key = (url.scheme ?? "").lowercased() + "://" + (url.host ?? "").lowercased()
                + ":" + String(url.port ?? -1)
            guard seen.insert(key).inserted else { continue }
            out.append(url)
        }
        return out
    }

    enum CodingKeys: String, CodingKey {
        case kind, baseURL, username, password, playlistURL, epgURL, alternateBaseURLs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(IPTVSourceKind.self, forKey: .kind)
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL)
        username = try c.decodeIfPresent(String.self, forKey: .username)
        password = try c.decodeIfPresent(String.self, forKey: .password)
        playlistURL = try c.decodeIfPresent(String.self, forKey: .playlistURL)
        epgURL = try c.decodeIfPresent(String.self, forKey: .epgURL)
        alternateBaseURLs = try c.decodeIfPresent([String].self, forKey: .alternateBaseURLs) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encodeIfPresent(baseURL, forKey: .baseURL)
        try c.encodeIfPresent(username, forKey: .username)
        try c.encodeIfPresent(password, forKey: .password)
        try c.encodeIfPresent(playlistURL, forKey: .playlistURL)
        try c.encodeIfPresent(epgURL, forKey: .epgURL)
        if !alternateBaseURLs.isEmpty {
            try c.encode(alternateBaseURLs, forKey: .alternateBaseURLs)
        }
    }

    public var isComplete: Bool {
        switch kind {
        case .xtream:
            return !(baseURL ?? "").isEmpty && !(username ?? "").isEmpty && !(password ?? "").isEmpty
        case .m3u:
            return !(playlistURL ?? "").isEmpty
        }
    }

    /// Nom d’affichage par défaut (hôte), sans secrets.
    public var suggestedDisplayName: String {
        switch kind {
        case .xtream:
            return URL(string: baseURL ?? "")?.host ?? "Xtream"
        case .m3u:
            return URL(string: playlistURL ?? "")?.host ?? "M3U"
        }
    }
}

/// Fournisseur IPTV (Xtream ou M3U). Métadonnées + credentials ; stockage Keychain côté app.
public struct IPTVProvider: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var name: String
    public var credentials: IPTVCredentials
    public var isEnabled: Bool
    public var sortOrder: Int
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        credentials: IPTVCredentials,
        isEnabled: Bool = true,
        sortOrder: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.credentials = credentials
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    public var isReady: Bool { isEnabled && credentials.isComplete }
}

public struct IPTVCategory: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Politique d’ID chaîne (stable entre rechargements) :
/// - **Xtream** : `stream_id` API → `streamId` ; `id` local = `stream_id` (+ `#2`, `#3`… si doublon).
/// - **M3U** : `tvg-id` si présent, sinon hash SHA256 court `m3u-<8 hex>` (URL + nom) — jamais l’index ligne.
/// - **Multi-provider** : `id` global = `providerId:streamId` via `namespaced(forProvider:)` ; l’API garde `streamId`.
/// - `epgChannelId` reste le tvg-id / epg_channel_id brut (jointure XMLTV), indépendant du suffixe `#n`.
public struct IPTVChannel: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var logoURL: URL?
    public var categoryId: String?
    public var groupTitle: String?
    /// URL de lecture directe (M3U) ; pour Xtream, construite à la demande.
    public var streamURL: URL?
    public var epgChannelId: String?
    /// Fournisseur propriétaire (multi-sources). Vide = legacy mono-source.
    public var providerId: String
    /// Id local API (stream_id Xtream / id M3U) — distinct de `id` namespacé.
    public var streamId: String

    public init(
        id: String,
        name: String,
        logoURL: URL? = nil,
        categoryId: String? = nil,
        groupTitle: String? = nil,
        streamURL: URL? = nil,
        epgChannelId: String? = nil,
        providerId: String = "",
        streamId: String? = nil
    ) {
        self.id = id
        self.name = name
        self.logoURL = logoURL
        self.categoryId = categoryId
        self.groupTitle = groupTitle
        self.streamURL = streamURL
        self.epgChannelId = epgChannelId
        self.providerId = providerId
        self.streamId = streamId ?? id
    }

    /// Id API Xtream / EPG short (jamais le préfixe provider).
    public var apiStreamId: String {
        streamId.isEmpty ? id : streamId
    }

    /// Préfixe provider + id local unique (y compris suffixe `#n`) pour l’index global.
    /// `streamId` API reste le brut Xtream (sans `#n`) pour la lecture.
    public func namespaced(forProvider providerId: String) -> IPTVChannel {
        if self.providerId == providerId, id.hasPrefix("\(providerId):") {
            return self
        }
        let localUnique = id
        var copy = self
        copy.providerId = providerId
        if copy.streamId.isEmpty {
            copy.streamId = localUnique
        }
        copy.id = "\(providerId):\(localUnique)"
        if let cat = categoryId, !cat.isEmpty, !cat.hasPrefix("\(providerId):") {
            copy.categoryId = "\(providerId):\(cat)"
        }
        return copy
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

/// Annuaire borné des `<channel>` XMLTV (ids + noms normalisés → id).
public struct XMLTVChannelDirectory: Sendable, Equatable {
    public var idByNormalizedName: [String: String]
    public var ids: Set<String>

    public init(idByNormalizedName: [String: String] = [:], ids: Set<String> = []) {
        self.idByNormalizedName = idByNormalizedName
        self.ids = ids
    }

    public static let empty = XMLTVChannelDirectory()
}

/// Stats de jointure catalogue ↔ guide (pas d’appel UI dans cette phase).
public struct IPTVEPGMatchReport: Sendable, Equatable {
    public var total: Int
    public var matchedByEPGId: Int
    public var matchedByName: Int
    public var matchedByLocalId: Int
    public var unmatched: Int
    /// Échantillon de noms non jointés (max 10).
    public var sampleUnmatchedNames: [String]

    public init(
        total: Int = 0,
        matchedByEPGId: Int = 0,
        matchedByName: Int = 0,
        matchedByLocalId: Int = 0,
        unmatched: Int = 0,
        sampleUnmatchedNames: [String] = []
    ) {
        self.total = total
        self.matchedByEPGId = matchedByEPGId
        self.matchedByName = matchedByName
        self.matchedByLocalId = matchedByLocalId
        self.unmatched = unmatched
        self.sampleUnmatchedNames = Array(sampleUnmatchedNames.prefix(10))
    }
}

/// Progression de chargement multi-providers (UI non bloquante).
public struct IPTVLoadProgress: Equatable, Sendable {
    public var finished: Int
    public var total: Int
    public var currentName: String?

    public init(finished: Int, total: Int, currentName: String? = nil) {
        self.finished = finished
        self.total = max(total, 0)
        self.currentName = currentName
    }

    public var fraction: Double {
        guard total > 0 else { return 1 }
        return Double(finished) / Double(total)
    }
}

public enum IPTVError: Error, LocalizedError, Sendable, Equatable {
    case incompleteCredentials
    case invalidBaseURL
    case httpStatus(Int)
    case decoding
    case circuitOpen
    case emptyPlaylist
    /// Playlist / réponse au-delà des budgets mémoire (octets).
    case playlistTooLarge
    /// Trop d’entrées M3U pour un import sûr sur Apple TV.
    case playlistEntryLimit

    public var errorDescription: String? {
        switch self {
        case .incompleteCredentials: return "Identifiants IPTV incomplets"
        case .invalidBaseURL: return "URL serveur Xtream invalide"
        case .httpStatus(let code): return "Erreur HTTP \(code)"
        case .decoding: return "Réponse IPTV illisible"
        case .circuitOpen: return "Serveur IPTV temporairement bloqué (anti-ban)"
        case .emptyPlaylist: return "Playlist M3U vide"
        case .playlistTooLarge: return "Playlist M3U trop volumineuse pour un import sûr"
        case .playlistEntryLimit: return "Playlist M3U : trop de chaînes pour un import sûr"
        }
    }
}
