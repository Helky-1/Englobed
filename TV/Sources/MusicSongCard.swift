import SwiftUI
import YouTubeMusicKit

struct MusicSongCard: View {
    let song: MusicSong
    let onPlay: () -> Void

    @Environment(\.musicSongMenuPresented) private var menuPresented
    @Environment(\.musicSongMenuController) private var menuController

    var body: some View {
        MediaCard(
            title: song.title,
            subtitle: metaText,
            systemImage: "music.note",
            artworkURL: song.thumbnailURL.flatMap(URL.init(string:)),
            shape: .square11,
            width: EnglobedTheme.Design.gridWidth6,
            badgeText: song.durationText,
            accessibilityLabelText: L("Play %@", song.title),
            action: open
        )
        .focusedValue(\.musicSong, song)
        .accessibilityAction(named: Text(L("Actions for %@", song.title))) {
            menuController?.open(song)
        }
    }

    private var metaText: String {
        var parts: [String] = []
        if !song.artistsText.isEmpty { parts.append(song.artistsText) }
        if let album = song.album, !album.isEmpty { parts.append(album) }
        return parts.joined(separator: " • ")
    }

    private func open() {
        guard !menuPresented else { return }
        onPlay()
    }
}
