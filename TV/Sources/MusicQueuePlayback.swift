import Foundation
import YouTubeMusicKit

struct MusicQueuePlayback {
    let current: Item
    let upNext: [Item]
    let history: [Item]
    /// Ordre original réel de la file (LOT 4.7-1) : porté par le chemin « Shuffle »
    /// de fiche pour que la session ne ré-applique pas le shuffle persistant.
    let originalQueueIDs: [String]?
    let radio: YouTubeMusicRadioState?

    init(
        current: Item,
        upNext: [Item],
        history: [Item],
        originalQueueIDs: [String]? = nil,
        radio: YouTubeMusicRadioState? = nil
    ) {
        self.current = current
        self.upNext = upNext
        self.history = history
        self.originalQueueIDs = originalQueueIDs
        self.radio = radio
    }
}
