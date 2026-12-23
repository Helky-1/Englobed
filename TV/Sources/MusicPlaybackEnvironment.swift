import SwiftUI

extension EnvironmentValues {
    @Entry var musicPlaybackSession: MusicPlaybackSession?
    @Entry var openMusicNowPlaying: (() -> Void)?
}
