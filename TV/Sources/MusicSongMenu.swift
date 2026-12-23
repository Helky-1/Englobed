import SwiftUI
import YouTubeMusicKit

/// Feuille d'actions d'un titre musical : radio, paroles, album.
struct MusicSongMenu: View {
    let song: MusicSong
    let lyricsEnabled: Bool
    let onRadio: () -> Void
    let onLyrics: () -> Void
    /// Browse ID de l'album, si connu.
    let onAlbum: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var favoritesStore = MusicFavoritesStore.shared

    private var isFavorite: Bool {
        favoritesStore.isFavorite(song)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            VStack(alignment: .leading, spacing: Theme.px(4)) {
                Text(song.title)
                    .font(Theme.font(Theme.xl, .semibold))
                    .lineLimit(2)
                if !song.artistsText.isEmpty {
                    Text(song.artistsText)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
            }

            Button {
                favoritesStore.toggle(song)
                dismiss()
            } label: {
                Label(
                    isFavorite ? L("Remove from favorites") : L("Add to favorites"),
                    systemImage: isFavorite ? "heart.fill" : "heart"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(MenuRowStyle())

            Button {
                onRadio()
            } label: {
                Label(L("Start radio"), systemImage: "dot.radiowaves.left.and.right")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(MenuRowStyle())

            if lyricsEnabled {
                Button {
                    onLyrics()
                } label: {
                    Label(L("View lyrics"), systemImage: "text.quote")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MenuRowStyle())
            } else {
                Text(L("Lyrics are turned off in YouTube Music settings."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let albumID = song.albumBrowseID, !albumID.isEmpty {
                Button {
                    onAlbum(albumID)
                } label: {
                    Label(L("Go to album"), systemImage: "square.stack")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MenuRowStyle())
            }

            Button(L("Cancel")) { dismiss() }
                .buttonStyle(SoftPillStyle())
        }
        .padding(Theme.px(32))
        .frame(width: Theme.px(480))
    }
}

private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.base, .medium))
                .padding(.horizontal, Theme.px(16))
                .frame(height: Theme.px(52))
                .background(
                    focused ? Color.white.opacity(0.08) : Color.white.opacity(0.03),
                    in: .rect(cornerRadius: Theme.px(10))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .stroke(focused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                }
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
