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
        let current = YouTubeLocalContentFilterPolicy.validated(filters)
        var result: [Item] = []
        result.reserveCapacity(limit)
        for entry in history {
            // L'historique est trié du plus récent au plus ancien : on s'arrête
            // dès que assez de cartes visibles sont trouvées.
            guard result.count < limit else { break }
            guard entry.metadata.origin == .youtube else { continue }
            guard entry.metadata.isShort != true else { continue }
            guard let resumeMs = YouTubeProgressStore.resumeMs(for: entry.videoID) else { continue }
            guard current.allows(
                videoID: entry.videoID,
                channelID: entry.metadata.channelID,
                isShort: entry.metadata.isShort
            ) else { continue }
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
            result.append(item)
        }
        return result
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
