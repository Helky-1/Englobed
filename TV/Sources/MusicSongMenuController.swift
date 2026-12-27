import Observation
import YouTubeMusicKit

enum MusicSongQueueInsertion: String, Equatable, Sendable {
    case playNext
    case append
}

struct MusicSongQueueRequest: Identifiable, Equatable {
    let occurrence: MusicSongOccurrence
    let insertion: MusicSongQueueInsertion

    var id: String { "\(occurrence.id)|\(insertion.rawValue)" }
}

@Observable
@MainActor
final class MusicSongMenuController {
    var menuSong: MusicSongOccurrence?
    var showingLyrics = false
    var notice: String?
    var radioSong: MusicSongOccurrence?
    var lyricsSong: MusicSongOccurrence?
    var queueRequest: MusicSongQueueRequest?

    func open(_ song: MusicSong) {
        menuSong = MusicSongOccurrence(song: song)
    }

    func enqueue(_ song: MusicSong, insertion: MusicSongQueueInsertion) {
        menuSong = nil
        queueRequest = MusicSongQueueRequest(
            occurrence: MusicSongOccurrence(song: song),
            insertion: insertion
        )
    }

    func reset() {
        menuSong = nil
        showingLyrics = false
        notice = nil
        radioSong = nil
        lyricsSong = nil
        queueRequest = nil
    }
}
