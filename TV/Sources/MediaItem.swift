import EnglobeDCore
import Foundation
import YouTubeKit
import YouTubeMusicKit

// MARK: - Domaine UI / player (Stremio + IPTV + Twitch)

/// Progression de lecture (reprise, vu, favori).
struct MediaProgress: Decodable, Hashable {
    var playbackPositionTicks: Int64? = nil
    var playedPercentage: Double? = nil
    var played: Bool? = nil
    var isFavorite: Bool? = nil
    var unplayedItemCount: Int? = nil
    var lastPlayedDate: String? = nil
}

typealias UserData = MediaProgress

/// Métadonnées transverses (id partagé Stremio, flags legacy).
struct MediaItemExtension: Decodable, Hashable {
    var genreRequired: Bool? = nil
    var showWatchedAt: String? = nil
    var filler: Bool? = nil
    var recap: Bool? = nil
    var catchup: Bool? = nil
    /// Id canonique (ex. id Stremio) quand l’id local diffère.
    var sharedId: String? = nil
}

typealias ItemExtension = MediaItemExtension

/// Kind métier ; `MediaItem.type` reste un string d’affichage (`Movie`, `Series`, …).
enum MediaKind: String, Hashable {
    case movie = "Movie"
    case series = "Series"
    case episode = "Episode"
    case season = "Season"
    case channel = "TvChannel"
    /// Stremio live / sports (`type: tv`), distinct de l’IPTV `TvChannel`.
    case stremioTV = "Tv"
    /// Stremio `type: channel` (addons live), distinct de l’IPTV `TvChannel`.
    case stremioChannel = "Channel"
    case program = "Program"
    case twitchStream = "TwitchStream"
    case twitchGame = "TwitchGame"
    case youtubeVideo = "YouTubeVideo"
    /// Titre YouTube Music — video ID YouTube, lecture via le même résolveur.
    case musicTrack = "MusicTrack"
    case folder
    case other

    init(type: String?) {
        switch type {
        case "Movie": self = .movie
        case "Series": self = .series
        case "Episode": self = .episode
        case "Season": self = .season
        case "TvChannel": self = .channel
        case "Tv": self = .stremioTV
        case "Channel": self = .stremioChannel
        case "Program": self = .program
        case "TwitchStream": self = .twitchStream
        case "TwitchGame": self = .twitchGame
        case "YouTubeVideo": self = .youtubeVideo
        case "MusicTrack": self = .musicTrack
        case "CollectionFolder", "BoxSet", "Folder": self = .folder
        default: self = .other
        }
    }
}

/// Élément catalogue / lecture pour Stremio, IPTV et Twitch.
struct MediaItem: Decodable, Identifiable, Hashable {
    var id: String
    var name: String?
    var originalTitle: String?
    /// Type d’affichage (`Movie`, `Series`, `Episode`, `TvChannel`, …).
    var type: String?
    var musicSong: MusicSong?
    var seriesName: String?
    var seriesId: String?
    var childCount: Int?
    var playlistItemId: String?
    var seasonId: String?
    var indexNumber: Int?
    var parentIndexNumber: Int?
    var overview: String?
    var productionYear: Int?
    var originCountry: String?
    var originalLanguage: String?
    var runTimeTicks: Int64?
    var isShort: Bool?
    var officialRating: String?
    var communityRating: Double?
    var genres: [String]?
    var tags: [String]?
    var collectionType: String?
    /// Affiches : URL http(s) absolue (bridges).
    var imageTags: [String: String]?
    var backdropImageTags: [String]?
    var parentBackdropItemId: String?
    var parentBackdropImageTags: [String]?
    var seriesPrimaryImageTag: String?
    var parentThumbItemId: String?
    var parentThumbImageTag: String?
    var parentLogoItemId: String?
    var parentLogoImageTag: String?
    var locationType: String?
    var premiereDate: String?
    var taglines: [String]?
    var people: [Person]?
    var status: String?
    var userData: MediaProgress?
    var aiostreams: MediaItemExtension?
    var channelNumber: String?
    var channelId: String?
    var channelName: String?
    var startDate: String?
    var endDate: String?
    var episodeTitle: String?
    var currentProgram: Programme?
    var providerIds: [String: String]?
    var remoteTrailers: [RemoteTrailer]?
    var chapters: [ServerChapter]?
    var trickplay: [String: [String: TrickplaySheet]]?

    init(id: String, name: String? = nil, type: String? = nil) {
        self.id = id
        self.name = name
        self.type = type
    }

    var kind: MediaKind { MediaKind(type: type) }

    /// Id externe utile (Stremio shared id, sinon `id`).
    var externalId: String { aiostreams?.sharedId ?? id }

    func tag(_ kind: String) -> String? {
        imageTags?[kind.prefix(1).lowercased() + kind.dropFirst()] ?? imageTags?[kind]
    }

    var isEpisode: Bool { type == "Episode" }
    var isSeries: Bool { type == "Series" }
    var isMovie: Bool { type == "Movie" }
    var isFolder: Bool { type == "CollectionFolder" || type == "BoxSet" || type == "Folder" }
    /// Chaîne IPTV (`TvChannel`) — lecture via IPTVStore, pas les addons Stremio.
    var isChannel: Bool { type == "TvChannel" }
    /// Titre YouTube Music — id `youtube:video:` comme le link player, type dédié.
    var isMusicTrack: Bool { type == MediaKind.musicTrack.rawValue }
    /// Live Stremio (`tv` / `channel`) — lecture via streams d’addons (ex. Nuvio Sports).
    var isStremioLive: Bool { type == "Tv" || type == "Channel" }

    var unstarted: Bool {
        isEpisode && userData?.played != true && (userData?.playbackPositionTicks ?? 0) == 0
    }

    func animeClassification(manualOverride: Bool? = nil) -> AnimeClassification {
        AnimeClassificationPolicy.classify(AnimeMetadata(
            ids: [seriesId, externalId, id].compactMap { $0 },
            providerIDs: providerIds ?? [:],
            genres: genres ?? [],
            tags: tags ?? [],
            mediaType: type,
            originCountry: originCountry,
            originalLanguage: originalLanguage,
            manualOverride: manualOverride,
            name: seriesName ?? name,
            studios: animeStudioNames
        ))
    }

    /// Noms de studios / réalisateurs extraits des personnes et provider IDs, pour la détection anime.
    var animeStudioNames: [String] {
        var names: [String] = []
        for person in people ?? [] {
            let role = (person.type ?? person.role ?? "").lowercased()
            if role.contains("director") || role.contains("studio") || role.contains("production") {
                if let name = person.name, !name.isEmpty { names.append(name) }
            }
        }
        for (key, value) in providerIds ?? [:] {
            let k = key.lowercased()
            if k.contains("studio") || k.contains("production") {
                if !value.isEmpty { names.append(value) }
            }
        }
        return names
    }

    var starts: Date? { parseDate(startDate) }
    var ends: Date? { parseDate(endDate) }

    var resumeMs: Double? {
        guard let ticks = userData?.playbackPositionTicks, ticks > 0 else { return nil }
        return Double(ticks) / 10_000
    }

    var runtimeMinutes: Int? {
        runTimeTicks.map { Int($0 / 600_000_000) }.flatMap { $0 > 0 ? $0 : nil }
    }

    var displayTitle: String {
        guard isEpisode else { return name ?? "" }
        return [episodeCode, name ?? ""].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var episodeCode: String? {
        guard let episode = indexNumber else { return nil }
        return MediaFormat.episodeCode(season: parentIndexNumber, episode: episode)
    }

    var playable: Bool {
        isSeries || isChannel || isStremioLive || type == MediaKind.youtubeVideo.rawValue
            || type == MediaKind.musicTrack.rawValue
            || ((type == "Movie" || isEpisode) && locationType != "Virtual")
    }

    var timeLeft: String? {
        guard let total = runTimeTicks, let at = userData?.playbackPositionTicks, at > 0, total > at else { return nil }
        let minutes = Int((total - at) / 600_000_000)
        guard minutes > 0 else { return nil }
        let left = minutes >= 60 ? L("%@h %@m", "\(minutes / 60)", "\(minutes % 60)") : L("%@m", "\(minutes)")
        return L("%@ left", left)
    }

    var runtimeText: String? {
        guard let minutes = runtimeMinutes else { return nil }
        return minutes >= 60 ? L("%@h %@m", "\(minutes / 60)", "\(minutes % 60)") : L("%@m", "\(minutes)")
    }
}

/// Compat : tout le code existant qui parle encore de `Item`.
typealias Item = MediaItem

struct ServerChapter: Decodable, Hashable {
    var startPositionTicks: Int64?
    var name: String?
    var imageTag: String?
}

struct TrickplaySheet: Decodable, Hashable {
    var width: Int?
    var height: Int?
    var tileWidth: Int?
    var tileHeight: Int?
    var thumbnailCount: Int?
    var interval: Int?
}

struct RemoteTrailer: Decodable, Hashable {
    var url: String?
    var name: String?

    var youTubeId: String? {
        guard let url else { return nil }
        return YouTubeURLParser.videoID(from: url)?.rawValue
    }
}

/// Programme EPG / Live TV (fenêtre courante).
struct Programme: Decodable, Hashable {
    var id: String
    var name: String?
    var episodeTitle: String?
    var startDate: String?
    var endDate: String?

    var starts: Date? { parseDate(startDate) }
    var ends: Date? { parseDate(endDate) }
}

func airedShare(from start: Date?, to end: Date?, now: Date) -> Double {
    guard let start, let end, end > start else { return 0 }
    return min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start)))
}
