import Observation
import YouTubeMusicKit

@Observable
@MainActor
final class MusicSongMenuController {
    var menuSong: MusicSongOccurrence?
    var showingLyrics = false
    var notice: String?
    var radioSong: MusicSongOccurrence?
    var lyricsSong: MusicSongOccurrence?

    func open(_ song: MusicSong) {
        menuSong = MusicSongOccurrence(song: song)
    }

    func reset() {
        menuSong = nil
        showingLyrics = false
        notice = nil
        radioSong = nil
        lyricsSong = nil
    }
}
