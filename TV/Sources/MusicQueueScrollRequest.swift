import Foundation

struct MusicQueueScrollRequest: Equatable {
    let focus: MusicQueueFocus
    let generation: UInt64
}
