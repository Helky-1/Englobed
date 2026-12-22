import Foundation
import YouTubeKit

public struct MusicFavorites: Equatable, Sendable, Codable {
    public private(set) var songs: [MusicSong]

    public var isEmpty: Bool { songs.isEmpty }

    public init(songs: [MusicSong] = []) {
        var seen: Set<YouTubeVideoID> = []
        self.songs = songs.filter { seen.insert($0.videoID).inserted }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let songs = try container.decodeIfPresent([MusicSong].self, forKey: .songs) ?? []
        self.init(songs: songs)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(songs, forKey: .songs)
    }

    public func contains(_ song: MusicSong) -> Bool {
        songs.contains { $0.videoID == song.videoID }
    }

    public mutating func toggle(_ song: MusicSong) {
        if let index = songs.firstIndex(where: { $0.videoID == song.videoID }) {
            songs.remove(at: index)
        } else {
            songs.insert(song, at: 0)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case songs
    }
}
