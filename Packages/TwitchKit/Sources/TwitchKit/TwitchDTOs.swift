import Foundation

// MARK: - Tokens

public struct TwitchTokens: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String
    public var scopes: [String]
    public var expiresAt: Date
    public var userID: String?
    public var login: String?
    public var displayName: String?

    public init(
        accessToken: String,
        refreshToken: String,
        scopes: [String] = [],
        expiresAt: Date,
        userID: String? = nil,
        login: String? = nil,
        displayName: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.scopes = scopes
        self.expiresAt = expiresAt
        self.userID = userID
        self.login = login
        self.displayName = displayName
    }

    public var isExpired: Bool {
        Date() >= expiresAt.addingTimeInterval(-300)
    }
}

public struct TwitchDeviceCode: Decodable, Sendable, Equatable {
    public let deviceCode: String
    public let userCode: String
    public let verificationURI: String
    public let expiresIn: TimeInterval
    public let interval: TimeInterval

    enum CodingKeys: String, CodingKey {
        case deviceCode = "device_code"
        case userCode = "user_code"
        case verificationURI = "verification_uri"
        case expiresIn = "expires_in"
        case interval
    }

    public var verificationURL: URL? { URL(string: verificationURI) }
}

public struct TwitchTokenResponse: Decodable, Sendable, Equatable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresIn: TimeInterval
    public let scope: ScopeField?
    public let tokenType: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case scope
        case tokenType = "token_type"
    }

    public enum ScopeField: Decodable, Sendable, Equatable {
        case string(String)
        case array([String])

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let values = try? container.decode([String].self) {
                self = .array(values)
            } else if let value = try? container.decode(String.self) {
                self = .string(value)
            } else {
                self = .array([])
            }
        }

        public var values: [String] {
            switch self {
            case .string(let value):
                return value.split(separator: " ").map(String.init).filter { !$0.isEmpty }
            case .array(let values):
                return values
            }
        }
    }

    public func tokens(previousRefreshToken: String? = nil) -> TwitchTokens {
        TwitchTokens(
            accessToken: accessToken,
            refreshToken: refreshToken ?? previousRefreshToken ?? "",
            scopes: scope?.values ?? [],
            expiresAt: Date().addingTimeInterval(expiresIn)
        )
    }
}

struct TwitchOAuthErrorBody: Decodable, Sendable {
    let status: Int?
    let message: String?
}

// MARK: - Helix

struct TwitchHelixList<T: Decodable & Sendable>: Decodable, Sendable {
    let data: [T]
    let pagination: TwitchPagination?
}

struct TwitchPagination: Decodable, Sendable, Equatable {
    let cursor: String?
}

public struct TwitchHelixPage<T: Sendable>: Sendable {
    public var data: [T]
    public var cursor: String?

    public init(data: [T], cursor: String? = nil) {
        self.data = data
        self.cursor = cursor
    }
}

public struct TwitchUserDTO: Decodable, Sendable, Equatable {
    public let id: String
    public let login: String
    public let displayName: String
    public let description: String?
    public let profileImageURL: String?
    public let offlineImageURL: String?

    enum CodingKeys: String, CodingKey {
        case id, login, description
        case displayName = "display_name"
        case profileImageURL = "profile_image_url"
        case offlineImageURL = "offline_image_url"
    }
}

public struct TwitchStreamDTO: Decodable, Sendable, Equatable {
    public let id: String
    public let userID: String
    public let userLogin: String
    public let userName: String
    public let gameID: String?
    public let gameName: String?
    public let type: String?
    public let title: String
    public let viewerCount: Int?
    public let startedAt: String?
    public let language: String?
    public let thumbnailURL: String?
    public let isMature: Bool?

    public init(
        id: String,
        userID: String,
        userLogin: String,
        userName: String,
        gameID: String? = nil,
        gameName: String? = nil,
        type: String? = "live",
        title: String,
        viewerCount: Int? = nil,
        startedAt: String? = nil,
        language: String? = nil,
        thumbnailURL: String? = nil,
        isMature: Bool? = nil
    ) {
        self.id = id
        self.userID = userID
        self.userLogin = userLogin
        self.userName = userName
        self.gameID = gameID
        self.gameName = gameName
        self.type = type
        self.title = title
        self.viewerCount = viewerCount
        self.startedAt = startedAt
        self.language = language
        self.thumbnailURL = thumbnailURL
        self.isMature = isMature
    }

    enum CodingKeys: String, CodingKey {
        case id, type, title, language
        case userID = "user_id"
        case userLogin = "user_login"
        case userName = "user_name"
        case gameID = "game_id"
        case gameName = "game_name"
        case viewerCount = "viewer_count"
        case startedAt = "started_at"
        case thumbnailURL = "thumbnail_url"
        case isMature = "is_mature"
    }

    public var isLive: Bool { (type ?? "live") == "live" }

    public func thumbnail(width: Int = 640, height: Int = 360, cacheBust: String? = nil) -> URL? {
        guard let template = thumbnailURL else { return nil }
        let filled = template
            .replacingOccurrences(of: "{width}", with: "\(width)")
            .replacingOccurrences(of: "{height}", with: "\(height)")
        guard var components = URLComponents(string: filled) else { return URL(string: filled) }
        // L’URL Twitch preview est stable ; un query `t` force le rechargement image (mémoire + HTTP).
        if let cacheBust, !cacheBust.isEmpty {
            var items = components.queryItems ?? []
            items.removeAll { $0.name == "t" }
            items.append(URLQueryItem(name: "t", value: cacheBust))
            components.queryItems = items
        }
        return components.url
    }
}

public struct TwitchGameDTO: Decodable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let boxArtURL: String?

    enum CodingKeys: String, CodingKey {
        case id, name
        case boxArtURL = "box_art_url"
    }

    public func boxArt(width: Int = 285, height: Int = 380) -> URL? {
        guard let template = boxArtURL else { return nil }
        let filled = template
            .replacingOccurrences(of: "{width}", with: "\(width)")
            .replacingOccurrences(of: "{height}", with: "\(height)")
        return URL(string: filled)
    }
}

public struct TwitchFollowedChannelDTO: Decodable, Sendable, Equatable {
    public let broadcasterID: String
    public let broadcasterLogin: String
    public let broadcasterName: String
    public let followedAt: String?

    enum CodingKeys: String, CodingKey {
        case broadcasterID = "broadcaster_id"
        case broadcasterLogin = "broadcaster_login"
        case broadcasterName = "broadcaster_name"
        case followedAt = "followed_at"
    }
}

/// Résultat Helix `GET /helix/search/channels`.
public struct TwitchSearchChannelDTO: Decodable, Sendable, Equatable {
    public let id: String
    public let broadcasterLogin: String
    public let displayName: String
    public let gameID: String?
    public let gameName: String?
    public let title: String?
    public let thumbnailURL: String?
    public let isLive: Bool
    public let broadcasterLanguage: String?
    public let startedAt: String?
    public let tags: [String]?

    enum CodingKeys: String, CodingKey {
        case id, title, tags
        case broadcasterLogin = "broadcaster_login"
        case displayName = "display_name"
        case gameID = "game_id"
        case gameName = "game_name"
        case thumbnailURL = "thumbnail_url"
        case isLive = "is_live"
        case broadcasterLanguage = "broadcaster_language"
        case startedAt = "started_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        broadcasterLogin = try c.decode(String.self, forKey: .broadcasterLogin)
        displayName = try c.decode(String.self, forKey: .displayName)
        let rawGameID = try c.decodeIfPresent(String.self, forKey: .gameID)
        gameID = rawGameID.flatMap { $0.isEmpty ? nil : $0 }
        let rawGameName = try c.decodeIfPresent(String.self, forKey: .gameName)
        gameName = rawGameName.flatMap { $0.isEmpty ? nil : $0 }
        let rawTitle = try c.decodeIfPresent(String.self, forKey: .title)
        title = rawTitle.flatMap { $0.isEmpty ? nil : $0 }
        thumbnailURL = try c.decodeIfPresent(String.self, forKey: .thumbnailURL)
        isLive = try c.decodeIfPresent(Bool.self, forKey: .isLive) ?? false
        broadcasterLanguage = try c.decodeIfPresent(String.self, forKey: .broadcasterLanguage)
        let rawStarted = try c.decodeIfPresent(String.self, forKey: .startedAt)
        startedAt = rawStarted.flatMap { $0.isEmpty ? nil : $0 }
        tags = try c.decodeIfPresent([String].self, forKey: .tags)
    }

    /// Conversion légère pour l’UI / lecture quand `/helix/streams` n’a pas enrichi le hit.
    public func asStreamDTO() -> TwitchStreamDTO {
        TwitchStreamDTO(
            id: id,
            userID: id,
            userLogin: broadcasterLogin,
            userName: displayName,
            gameID: gameID,
            gameName: gameName,
            type: isLive ? "live" : "",
            title: title ?? displayName,
            viewerCount: nil,
            startedAt: startedAt,
            language: broadcasterLanguage,
            thumbnailURL: thumbnailURL,
            isMature: nil
        )
    }
}
