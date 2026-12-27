import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Feuille d'actions d'un titre musical : radio, paroles, album.
struct MusicSongMenu: View {
    let song: MusicSong
    let lyricsEnabled: Bool
    let onPlayNext: () -> Void
    let onAddToQueue: () -> Void
    let onRadio: () -> Void
    let onLyrics: () -> Void
    /// Browse ID de l'album, si connu.
    let onAlbum: (String) -> Void
    let onArtist: (String, String) -> Void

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

    private var artist: (browseID: String, name: String)? {
        guard let browseID = song.artistBrowseIDs.first, !browseID.isEmpty,
              let name = song.artists.first, !name.isEmpty else { return nil }
        return (browseID, name)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MediaTheme.cardSpacing) {
                VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                    Text(song.title)
                        .font(MediaTheme.font(.sectionTitle, .semibold))
                        .foregroundStyle(MediaTheme.textPrimary)
                        .lineLimit(2)
                    if !song.artistsText.isEmpty {
                        Text(song.artistsText)
                            .font(MediaTheme.font(.body))
                            .foregroundStyle(MediaTheme.textTertiary)
                            .lineLimit(1)
                    }
                }

                Button(action: onPlayNext) {
                    Label(L("Play next"), systemImage: "play.fill")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MusicSongMenuRowStyle())

                Button(action: onAddToQueue) {
                    Label(L("Add to queue"), systemImage: "list.bullets")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MusicSongMenuRowStyle())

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
                .buttonStyle(MediaMenuRowStyle(isSelected: isFavorite))

                Button(action: toggleWatchLater) {
                    Label(
                        isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                        systemImage: isInWatchLater ? "checkmark.circle" : "clock"
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(MediaMenuRowStyle(isSelected: isInWatchLater))
                if !isInWatchLater, localData.watchLater.count >= YouTubeLocalWatchLaterPolicy.limit {
                    Text(L("Watch later is full; the oldest entry will be removed."))
                        .font(MediaTheme.font(.metadata))
                        .foregroundStyle(MediaTheme.textTertiary)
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
                        .font(MediaTheme.font(.metadata))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let artist {
                    Button {
                        onArtist(artist.browseID, artist.name)
                    } label: {
                        Label(L("View artist"), systemImage: "person.fill")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(MusicSongMenuRowStyle())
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
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
        }
        .padding(MediaTheme.railSpacing)
        .frame(width: 720)
        .frame(maxHeight: 900)
        .task(id: song.queueEntryID) {
            await localData.load()
        }
        .onExitCommand { dismiss() }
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
