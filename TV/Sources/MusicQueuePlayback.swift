import Foundation
import YouTubeMusicKit

struct MusicQueuePlayback {
    let current: Item
    let upNext: [Item]
    let history: [Item]
    let radio: YouTubeMusicRadioState?

    init(
        current: Item,
        upNext: [Item],
        history: [Item],
        radio: YouTubeMusicRadioState? = nil
    ) {
        self.current = current
        self.upNext = upNext
        self.history = history
        self.radio = radio
    }
}
