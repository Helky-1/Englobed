import Foundation

public struct LrcLibCacheKey: Hashable, Sendable {
    public let track: String
    public let artist: String
    public let album: String?
    public let durationSeconds: Int?

    public init(track: String, artist: String, album: String? = nil, durationSeconds: Int? = nil) {
        self.track = Self.normalized(track)
        self.artist = Self.normalized(artist)
        self.album = album.map { Self.normalized($0) }.flatMap { $0.isEmpty ? nil : $0 }
        self.durationSeconds = durationSeconds.flatMap { value -> Int? in value > 0 ? value : nil }
    }

    private static func normalized(_ value: String) -> String {
        value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
    }
}

public actor LrcLibLyricCache {
    public static let shared = LrcLibLyricCache()
    public static let maximumEntries = 50
    public static let defaultTTL: TimeInterval = 6 * 60 * 60
    public static let maximumTTL: TimeInterval = 24 * 60 * 60

    private struct Entry {
        let lyrics: MusicLyrics
        let storedAt: Date
    }

    private var entries: [LrcLibCacheKey: Entry] = [:]
    private let ttl: TimeInterval
    private let now: () -> Date

    public init(
        ttl: TimeInterval = LrcLibLyricCache.defaultTTL,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.ttl = min(max(0, ttl), Self.maximumTTL)
        self.now = now
    }

    public func lyrics(for key: LrcLibCacheKey) -> MusicLyrics? {
        guard let entry = entries[key] else { return nil }
        let age = now().timeIntervalSince(entry.storedAt)
        guard age >= 0, age < ttl else {
            entries.removeValue(forKey: key)
            return nil
        }
        return entry.lyrics
    }

    public func store(_ lyrics: MusicLyrics, for key: LrcLibCacheKey) {
        if entries[key] == nil, entries.count >= Self.maximumEntries {
            if let oldest = entries.min(by: { $0.value.storedAt < $1.value.storedAt }) {
                entries.removeValue(forKey: oldest.key)
            }
        }
        entries[key] = Entry(lyrics: lyrics, storedAt: now())
    }

    public func removeAll() {
        entries.removeAll()
    }
}

public enum MusicLyricsOffsetPolicy: Sendable {
    public static let maximumOffsetSeconds: TimeInterval = 120

    public static func clamped(_ offset: TimeInterval) -> TimeInterval {
        guard offset.isFinite else { return 0 }
        return min(max(-maximumOffsetSeconds, offset), maximumOffsetSeconds)
    }

    public static func adjusted(startSeconds: Double?, offset: TimeInterval) -> Double? {
        guard let startSeconds, startSeconds.isFinite else { return nil }
        let adjusted = startSeconds + clamped(offset)
        return adjusted.isFinite ? max(0, adjusted) : nil
    }
}

public extension MusicLyrics {
    func adjusted(offset: TimeInterval) -> MusicLyrics {
        let offset = MusicLyricsOffsetPolicy.clamped(offset)
        let adjusted = lines.map { line in
            LyricLine(
                startSeconds: MusicLyricsOffsetPolicy.adjusted(startSeconds: line.startSeconds, offset: offset),
                text: line.text
            )
        }
        guard isSynced else { return MusicLyrics(lines: adjusted, source: source) }
        return MusicLyrics(
            lines: adjusted.sorted { ($0.startSeconds ?? .infinity) < ($1.startSeconds ?? .infinity) },
            source: source
        )
    }
}

public struct LrcLibSearchResult: Equatable, Sendable, Identifiable {
    public let id: Int
    public let trackName: String
    public let artistName: String
    public let albumName: String?
    public let durationSeconds: Int?
    public let lyrics: MusicLyrics

    public init(
        id: Int,
        trackName: String,
        artistName: String,
        albumName: String?,
        durationSeconds: Int?,
        lyrics: MusicLyrics
    ) {
        self.id = id
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.durationSeconds = durationSeconds
        self.lyrics = lyrics
    }
}
