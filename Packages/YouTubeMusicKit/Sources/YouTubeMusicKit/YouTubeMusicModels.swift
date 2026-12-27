import Foundation
import YouTubeKit

// MARK: - Domaine YouTube Music (mode invité)
//
// Modèles métier du navigateur musical. Un `MusicSong` est adossé à un video ID
// YouTube : la résolution du flux audio réutilise `YouTubeResolver` (YouTubeKit),
// comme le link player. Ce package ne fait ni OAuth ni player.

/// Un titre jouable : video ID YouTube + métadonnées musicales.
public struct MusicSong: Hashable, Identifiable, Sendable, Codable {
    /// Stable pour les listes et feuilles SwiftUI.
    public var id: String { listItemID ?? videoID.rawValue }
    public private(set) var queueEntryID: String

    public let videoID: YouTubeVideoID
    public let title: String
    /// Artistes dans l'ordre d'affichage.
    public let artists: [String]
    public let album: String?
    /// Browse ID de l'album (`MPREb…`) quand l'API le fournit.
    public let albumBrowseID: String?
    /// Browse IDs des artistes (`MPREb…` / `UC…`) quand l'API les fournit.
    public let artistBrowseIDs: [String]
    public let durationSeconds: Int?
    public let thumbnailURL: String?
    public let listItemID: String?

    public init(
        videoID: YouTubeVideoID,
        title: String,
        artists: [String] = [],
        album: String? = nil,
        albumBrowseID: String? = nil,
        artistBrowseIDs: [String] = [],
        durationSeconds: Int? = nil,
        thumbnailURL: String? = nil,
        listItemID: String? = nil,
        queueEntryID: String? = nil
    ) {
        self.videoID = videoID
        self.title = title
        self.artists = artists
        self.album = album
        self.albumBrowseID = albumBrowseID
        self.artistBrowseIDs = artistBrowseIDs
        self.durationSeconds = durationSeconds
        self.thumbnailURL = thumbnailURL
        self.listItemID = listItemID
        self.queueEntryID = queueEntryID ?? UUID().uuidString
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        videoID = try container.decode(YouTubeVideoID.self, forKey: .videoID)
        title = try container.decode(String.self, forKey: .title)
        artists = try container.decodeIfPresent([String].self, forKey: .artists) ?? []
        album = try container.decodeIfPresent(String.self, forKey: .album)
        albumBrowseID = try container.decodeIfPresent(String.self, forKey: .albumBrowseID)
        artistBrowseIDs = try container.decodeIfPresent([String].self, forKey: .artistBrowseIDs) ?? []
        durationSeconds = try container.decodeIfPresent(Int.self, forKey: .durationSeconds)
        thumbnailURL = try container.decodeIfPresent(String.self, forKey: .thumbnailURL)
        listItemID = try container.decodeIfPresent(String.self, forKey: .listItemID)
        queueEntryID = try container.decodeIfPresent(String.self, forKey: .queueEntryID) ?? UUID().uuidString
    }

    private enum CodingKeys: String, CodingKey {
        case videoID, title, artists, album, albumBrowseID, artistBrowseIDs
        case durationSeconds, thumbnailURL, listItemID, queueEntryID
    }

    public static func == (lhs: MusicSong, rhs: MusicSong) -> Bool {
        lhs.queueEntryID == rhs.queueEntryID &&
        lhs.videoID == rhs.videoID &&
        lhs.title == rhs.title &&
        lhs.artists == rhs.artists &&
        lhs.album == rhs.album &&
        lhs.albumBrowseID == rhs.albumBrowseID &&
        lhs.artistBrowseIDs == rhs.artistBrowseIDs &&
        lhs.durationSeconds == rhs.durationSeconds &&
        lhs.thumbnailURL == rhs.thumbnailURL &&
        lhs.listItemID == rhs.listItemID
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(queueEntryID)
        hasher.combine(videoID)
        hasher.combine(title)
        hasher.combine(artists)
        hasher.combine(album)
        hasher.combine(albumBrowseID)
        hasher.combine(artistBrowseIDs)
        hasher.combine(durationSeconds)
        hasher.combine(thumbnailURL)
        hasher.combine(listItemID)
    }

    public mutating func regenerateQueueEntryID() {
        queueEntryID = UUID().uuidString
    }

    /// « Artiste1, Artiste2 » pour l'affichage.
    public var artistsText: String { artists.joined(separator: ", ") }

    public var durationText: String? {
        guard let durationSeconds, durationSeconds > 0 else { return nil }
        let minutes = durationSeconds / 60
        let seconds = durationSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

/// Le type d'une collection navigable.
public enum MusicCollectionKind: String, Hashable, Sendable, Codable {
    case album
    case playlist
    case artist
    case station
    case unknown
}

/// Une collection navigable : album, playlist, artiste ou mix.
public struct MusicCollection: Equatable, Identifiable, Sendable {
    /// Identité stable pour les listes SwiftUI.
    public var id: String { browseID }

    public let browseID: String
    public let title: String
    /// Sous-titre brut (artiste, année, nombre de titres…).
    public let subtitle: String?
    public let kind: MusicCollectionKind
    public let thumbnailURL: String?
    /// Paramètres browse opaques de l'endpoint (mix, radios…).
    public let params: String?

    public init(
        browseID: String,
        title: String,
        subtitle: String? = nil,
        kind: MusicCollectionKind = .unknown,
        thumbnailURL: String? = nil,
        params: String? = nil
    ) {
        self.browseID = browseID
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.thumbnailURL = thumbnailURL
        self.params = params
    }
}

/// Un item de rayon : titre jouable ou collection navigable.
public enum MusicShelfItem: Equatable, Sendable {
    case song(MusicSong)
    case collection(MusicCollection)
}

/// Un rayon horizontal de l'accueil / explore / recherche.
public struct MusicShelf: Equatable, Identifiable, Sendable {
    /// Identité stable dérivée du contenu (titre + premier item) : les rayons
    /// ne sont ni réordonnés ni édités une fois chargés, et deux rayons au même
    /// titre avec le même premier item seraient de vrais doublons de l'API.
    public var id: String {
        let first = items.first.map { item -> String in
            switch item {
            case .song(let song): return "song:\(song.id)"
            case .collection(let collection): return "collection:\(collection.browseID)"
            }
        } ?? "empty"
        return "\(title)|\(first)"
    }

    public let title: String
    public let strapline: String?
    public let items: [MusicShelfItem]

    public init(title: String, strapline: String? = nil, items: [MusicShelfItem]) {
        self.title = title
        self.strapline = strapline
        self.items = items
    }

    public var songs: [MusicSong] {
        items.compactMap { if case .song(let song) = $0 { return song }; return nil }
    }

    public var collections: [MusicCollection] {
        items.compactMap { if case .collection(let c) = $0 { return c }; return nil }
    }
}

/// Une catégorie « humeurs & genres » de la page Explorer.
public struct MusicMoodGenre: Equatable, Sendable {
    public let title: String
    public let browseID: String
    public let params: String?
    public let thumbnailURL: String?

    public init(title: String, browseID: String, params: String? = nil, thumbnailURL: String? = nil) {
        self.title = title
        self.browseID = browseID
        self.params = params
        self.thumbnailURL = thumbnailURL
    }
}

/// Une page de collection ouverte (album, playlist, artiste, mix) : en-tête + rayons.
public struct MusicCollectionPage: Equatable, Sendable {
    public let title: String
    public let subtitle: String?
    public let author: String?
    public let authorBrowseID: String?
    public let detailsText: String?
    public let thumbnailURL: String?
    public let shelves: [MusicShelf]

    public init(
        title: String,
        subtitle: String? = nil,
        author: String? = nil,
        authorBrowseID: String? = nil,
        detailsText: String? = nil,
        thumbnailURL: String? = nil,
        shelves: [MusicShelf]
    ) {
        self.title = title
        self.subtitle = subtitle
        self.author = author
        self.authorBrowseID = authorBrowseID
        self.detailsText = detailsText
        self.thumbnailURL = thumbnailURL
        self.shelves = shelves
    }

    /// Tous les titres de la page, dans l'ordre des rayons.
    public var songs: [MusicSong] {
        shelves.flatMap { $0.songs }
    }

    public var playbackShelf: MusicShelf? {
        shelves.first { !$0.songs.isEmpty }
    }

    public var playbackTracks: [MusicSong] {
        playbackShelf?.songs ?? []
    }

    public var totalDurationSeconds: Int? {
        let tracks = playbackTracks
        guard !tracks.isEmpty else { return nil }
        let durations = tracks.compactMap(\.durationSeconds)
        guard durations.count == tracks.count else { return nil }
        return durations.reduce(0, +)
    }

    public func appending(_ next: MusicCollectionPage) -> MusicCollectionPage {
        var merged = shelves
        let nextPrimaryIndex = next.shelves.firstIndex { !$0.songs.isEmpty }
        for (index, shelf) in next.shelves.enumerated() {
            if index == nextPrimaryIndex,
               let currentIndex = merged.firstIndex(where: { !$0.songs.isEmpty }) {
                let current = merged[currentIndex]
                merged[currentIndex] = MusicShelf(
                    title: current.title,
                    strapline: current.strapline,
                    items: current.items + shelf.items
                )
            } else {
                merged.append(shelf)
            }
        }
        return MusicCollectionPage(
            title: title.isEmpty ? next.title : title,
            subtitle: subtitle ?? next.subtitle,
            author: author ?? next.author,
            authorBrowseID: authorBrowseID ?? next.authorBrowseID,
            detailsText: detailsText ?? next.detailsText,
            thumbnailURL: thumbnailURL ?? next.thumbnailURL,
            shelves: merged
        )
    }
}

/// Les filtres de recherche YouTube Music (params protobuf base64 de l'API).
public enum MusicSearchFilter: String, CaseIterable, Sendable {
    case all
    case songs
    case videos
    case albums
    case artists
    case playlists

    /// `params` de l'endpoint `search` ; `nil` pour la recherche mixte.
    public var params: String? {
        switch self {
        case .all: return nil
        case .songs: return "EgWKAQIIAWoKEAkQChAFEAMQBA=="
        case .videos: return "EgWKAQIQAWoKEAkQChAFEAMQBA=="
        case .albums: return "EgWKAQIYAWoKEAkQChAFEAMQBA=="
        case .artists: return "EgWKAQIgAWoKEAkQChAFEAMQBA=="
        case .playlists: return "EgWKAQIoAWoKEAkQChAFEAMQBA=="
        }
    }
}

/// Une page de résultats de recherche : rayons mixtes (titres, albums, artistes…).
public struct MusicSearchPage: Equatable, Sendable {
    public let shelves: [MusicShelf]

    public init(shelves: [MusicShelf]) {
        self.shelves = shelves
    }

    public var songs: [MusicSong] { shelves.flatMap { $0.songs } }
    public var collections: [MusicCollection] { shelves.flatMap { $0.collections } }

    public var isEmpty: Bool { shelves.allSatisfy { $0.items.isEmpty } }
}

public struct MusicExplorePage: Equatable, Sendable {
    public let shelves: [MusicShelf]
    public let moods: [MusicMoodGenre]
    public let newReleases: [MusicShelf]
    public let charts: [MusicShelf]
    public let errors: [MusicError]

    public init(
        shelves: [MusicShelf],
        moods: [MusicMoodGenre],
        newReleases: [MusicShelf],
        charts: [MusicShelf],
        errors: [MusicError] = []
    ) {
        self.shelves = shelves
        self.moods = moods
        self.newReleases = newReleases
        self.charts = charts
        self.errors = errors
    }

    public var isEmpty: Bool {
        shelves.allSatisfy { $0.items.isEmpty }
            && newReleases.allSatisfy { $0.items.isEmpty }
            && charts.allSatisfy { $0.items.isEmpty }
            && moods.isEmpty
    }
}

/// Une ligne de paroles. `startSeconds == nil` : paroles non synchronisées.
public struct LyricLine: Equatable, Identifiable, Sendable {
    /// Identité stable pour ForEach / scrollTo : timestamp + texte. Une ligne
    /// strictement identique (même timestamp, même texte) serait un doublon
    /// du fichier LRC lui-même.
    public var id: String {
        "\(startSeconds.map { String($0) } ?? "plain")|\(text)"
    }

    public let startSeconds: Double?
    public let text: String

    public init(startSeconds: Double?, text: String) {
        self.startSeconds = startSeconds
        self.text = text
    }
}

/// Paroles d'un titre, typiquement depuis LrcLib.
public struct MusicLyrics: Equatable, Sendable {
    public let lines: [LyricLine]
    /// « lrclib » ou une autre source.
    public let source: String

    public init(lines: [LyricLine], source: String) {
        self.lines = lines
        self.source = source
    }

    public var isSynced: Bool { lines.contains { $0.startSeconds != nil } }
}

public enum MusicError: Error, LocalizedError, Equatable, Sendable {
    case invalidResponse
    case httpStatus(Int)
    case transport
    case cancelled
    case emptyFeed
    case notFound

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "YouTube Music returned an invalid response."
        case .httpStatus(let status):
            return "YouTube Music returned HTTP \(status)."
        case .transport:
            return "The YouTube Music request failed."
        case .cancelled:
            return "The YouTube Music request was cancelled."
        case .emptyFeed:
            return "YouTube Music returned an empty feed."
        case .notFound:
            return "Not found."
        }
    }
}
