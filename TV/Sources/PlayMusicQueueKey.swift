import SwiftUI

private struct PlayMusicQueueKey: EnvironmentKey {
    static let defaultValue: (MusicQueuePlayback) -> Void = { _ in }
}

extension EnvironmentValues {
    var playMusicQueue: (MusicQueuePlayback) -> Void {
        get { self[PlayMusicQueueKey.self] }
        set { self[PlayMusicQueueKey.self] = newValue }
    }
}
