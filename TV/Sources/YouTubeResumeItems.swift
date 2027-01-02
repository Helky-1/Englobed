import Foundation
import StremioKit
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Les vidéos YouTube reprenables de la rangée « Reprendre » de l'Accueil.
/// Historique local (`YouTubeLocalDataCenter`), origine .youtube (musique exclue),
/// progression reprenable, sans Shorts ni contenus filtrés, 10 au maximum.
/// Jamais écrites dans la bibliothèque Stremio ni envoyées au Top Shelf Stremio.
enum YouTubeResumeItems {
    static let limit = 10

    @MainActor
    static func items(
        from history: [YouTubeLocalHistoryEntry],
        filters: YouTubeLocalContentFilters
    ) -> [Item] {
        let candidates = history.compactMap { entry -> Item? in
            guard entry.metadata.origin == .youtube else { return nil }
            guard entry.metadata.isShort != true else { return nil }
            guard let resumeMs = YouTubeProgressStore.resumeMs(for: entry.videoID) else { return nil }
            var item = YouTubeLocalItemBridge.item(for: entry.metadata)
            var data = item.userData ?? UserData()
            data.playbackPositionTicks = Int64(resumeMs * 10_000)
            if let ticks = item.runTimeTicks, ticks > 0 {
                data.playedPercentage = resumeMs * 10_000 / Double(ticks) * 100
            }
            data.lastPlayedDate = StremioISO8601.string(
                from: Date(timeIntervalSince1970: entry.lastPlayedAt)
            )
            item.userData = data
            return item
        }
        return Array(YouTubeContentFilterBridge.visible(candidates, filters: filters).prefix(limit))
    }
}

/// Menu contextuel YouTube d'une carte « Reprendre » : lecture à la position de
/// reprise, retrait de la reprise — aucune action bibliothèque Stremio.
struct YouTubeResumeMenu: ViewModifier {
    let item: Item
    let play: () -> Void

    func body(content: Content) -> some View {
        content.contextMenu {
            Button { play() } label: {
                Label(L("Resume"), systemImage: "play.fill")
            }
            if let videoID = item.youtubeVideoID {
                Button { YouTubeProgressStore.clear(videoID) } label: {
                    Label(L("Remove from continue watching"), systemImage: "arrow.counterclockwise")
                }
            }
        }
    }
}

extension View {
    func youTubeResumeMenu(item: Item, play: @escaping () -> Void) -> some View {
        modifier(YouTubeResumeMenu(item: item, play: play))
    }
}
