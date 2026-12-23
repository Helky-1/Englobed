import SwiftUI
import YouTubeMusicKit

struct MusicMiniPlayerOverlay: ViewModifier {
    @Environment(MusicPlaybackSession.self) private var playback
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
                    hasActiveSession: playback.model != nil,
                    isFullScreenPresented: playback.isFullScreenPresented
                ) {
                    MusicMiniPlayerView(playback: playback, focus: $focused)
                }
            }
    }
}

extension View {
    func musicMiniPlayerOverlay() -> some View {
        modifier(MusicMiniPlayerOverlay())
    }
}
