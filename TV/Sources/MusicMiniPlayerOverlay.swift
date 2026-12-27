import SwiftUI
import YouTubeMusicKit

struct MusicMiniPlayerOverlay: ViewModifier {
    let openQueue: () -> Void

    @Environment(MusicPlaybackSession.self) private var playback
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer(
                    hasActiveSession: playback.model != nil,
                    isFullScreenPresented: playback.isFullScreenPresented
                ) {
                    MusicMiniPlayerView(
                        playback: playback,
                        focus: $focused,
                        openQueue: openQueue
                    )
                }
            }
    }
}

extension View {
    func musicMiniPlayerOverlay(openQueue: @escaping () -> Void) -> some View {
        modifier(MusicMiniPlayerOverlay(openQueue: openQueue))
    }
}
