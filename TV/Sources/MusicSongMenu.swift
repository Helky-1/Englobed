import SwiftUI
import YouTubeKit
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
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var showWatchLaterConfirmation = false
    @State private var showingPlaylistPicker = false

    private var isFavorite: Bool {
        favoritesStore.isFavorite(song)
    }

    private var watchLaterMetadata: YouTubeLocalVideoMetadata {
        YouTubeLocalVideoMetadata(
            videoID: song.videoID,
            title: song.title,
            channelName: song.artistsText.isEmpty ? nil : song.artistsText,
            channelID: song.artistBrowseIDs.compactMap(YouTubeChannelID.init).first,
            thumbnailURL: song.thumbnailURL,
            durationSeconds: song.durationSeconds,
            origin: .music
        )
    }

    private var isInWatchLater: Bool {
        localData.watchLater.contains { $0.videoID == song.videoID }
    }

    var body: some View {
        ScrollView {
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
                .buttonStyle(MusicSongMenuRowStyle())

                Button(action: toggleWatchLater) {
                    Label(
                        isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                        systemImage: isInWatchLater ? "checkmark.circle" : "clock"
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MusicSongMenuRowStyle())
                if !isInWatchLater, localData.watchLater.count >= YouTubeLocalWatchLaterPolicy.limit {
                    Text(L("Watch later is full; the oldest entry will be removed."))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                }

                Button {
                    showingPlaylistPicker = true
                } label: {
                    Label(L("Add to playlist"), systemImage: "text.badge.plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MusicSongMenuRowStyle())

                Button {
                    onRadio()
                } label: {
                    Label(L("Start radio"), systemImage: "dot.radiowaves.left.and.right")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MusicSongMenuRowStyle())

                if lyricsEnabled {
                    Button {
                        onLyrics()
                    } label: {
                        Label(L("View lyrics"), systemImage: "text.quote")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(MusicSongMenuRowStyle())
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
                    .buttonStyle(MusicSongMenuRowStyle())
                }

                Button(L("Cancel")) { dismiss() }
                    .buttonStyle(SoftPillStyle())
            }
        }
        .padding(Theme.px(32))
        .frame(width: Theme.px(480))
        .frame(maxHeight: Theme.px(600))
        .task {
            await localData.load()
        }
        .alert(L("Remove from Watch later?"), isPresented: $showWatchLaterConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmWatchLaterRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
        .sheet(isPresented: $showingPlaylistPicker) {
            MusicPlaylistPickerView(song: song, onFinished: { dismiss() })
        }
    }

    private func toggleWatchLater() {
        if isInWatchLater {
            showWatchLaterConfirmation = true
        } else {
            _ = localData.toggleWatchLater(metadata: watchLaterMetadata)
            dismiss()
        }
    }

    private func confirmWatchLaterRemoval() {
        _ = localData.removeWatchLater(song.videoID)
        dismiss()
    }
}
