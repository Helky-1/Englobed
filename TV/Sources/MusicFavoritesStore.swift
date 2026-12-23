import Observation
import YouTubeMusicKit

@Observable
@MainActor
final class MusicFavoritesStore {
    static let shared = MusicFavoritesStore()

    private let center: YouTubeLocalDataCenter

    var favorites: MusicFavorites { center.favorites }
    var songs: [MusicSong] { favorites.songs }

    init(center: YouTubeLocalDataCenter = .shared) {
        self.center = center
    }

    func isFavorite(_ song: MusicSong) -> Bool {
        favorites.contains(song)
    }

    func toggle(_ song: MusicSong) {
        center.update { snapshot in
            snapshot.toggle(favorite: song)
        }
    }

    func removeAll() {
        center.update { snapshot in
            snapshot.favorites = MusicFavorites()
        }
    }
}
