import SwiftUI
import YouTubeMusicKit

extension FocusedValues {
    @Entry var musicSong: MusicSong?
}

extension EnvironmentValues {
    @Entry var musicSongMenuPresented = false
}

struct MusicSongMenuModifier: ViewModifier {
    @FocusedValue(\.musicSong) private var focusedSong

    let presented: Bool
    let onMenu: (MusicSong) -> Void

    func body(content: Content) -> some View {
        content
            .environment(\.musicSongMenuPresented, presented)
            .overlay {
                PressHold(
                    presses: [.select],
                    begin: { _ in
                        guard !presented, let focusedSong else { return false }
                        onMenu(focusedSong)
                        return true
                    },
                    end: {}
                )
                .frame(width: 0, height: 0)
            }
    }
}

extension View {
    func musicSongMenu(
        presented: Bool,
        onMenu: @escaping (MusicSong) -> Void
    ) -> some View {
        modifier(MusicSongMenuModifier(presented: presented, onMenu: onMenu))
    }
}
