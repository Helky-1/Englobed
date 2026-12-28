import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct MusicSongMenu: View {
    let song: MusicSong
    let lyricsEnabled: Bool
    let onPlayNext: () -> Void
    let onAddToQueue: () -> Void
    let onRadio: () -> Void
    let onLyrics: () -> Void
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
        ZStack {
            EnglobedTheme.Design.background
                .ignoresSafeArea()
            OptionsPanel(title: song.title, onDismiss: { dismiss() }) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        if !song.artistsText.isEmpty {
                            Text(song.artistsText)
                                .font(EnglobedTheme.Design.font(.body))
                                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                                .lineLimit(2)
                                .padding(.bottom, EnglobedTheme.Design.space16)
                        }

                        ListRow(title: L("Play next"), systemImage: "play.fill", action: onPlayNext)
                        ListRow(title: L("Add to queue"), systemImage: "list.bullets", action: onAddToQueue)
                        ListRow(
                            title: isFavorite ? L("Remove from favorites") : L("Add to favorites"),
                            systemImage: isFavorite ? "heart.fill" : "heart",
                            isSelected: isFavorite,
                            action: {
                                favoritesStore.toggle(song)
                                dismiss()
                            }
                        )
                        ListRow(
                            title: isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                            systemImage: isInWatchLater ? "checkmark.circle" : "clock",
                            isSelected: isInWatchLater,
                            action: toggleWatchLater
                        )
                        if !isInWatchLater, localData.watchLater.count >= YouTubeLocalWatchLaterPolicy.limit {
                            Text(L("Watch later is full; the oldest entry will be removed."))
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        ListRow(
                            title: L("Add to playlist"),
                            systemImage: "text.badge.plus",
                            action: { showingPlaylistPicker = true }
                        )
                        ListRow(
                            title: L("Start radio"),
                            systemImage: "dot.radiowaves.left.and.right",
                            action: onRadio
                        )

                        if lyricsEnabled {
                            ListRow(
                                title: L("View lyrics"),
                                systemImage: "text.quote",
                                action: onLyrics
                            )
                        } else {
                            Text(L("Lyrics are turned off in YouTube Music settings."))
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if let artist {
                            ListRow(
                                title: L("View artist"),
                                systemImage: "person.fill",
                                action: { onArtist(artist.browseID, artist.name) }
                            )
                        }
                        if let albumID = song.albumBrowseID, !albumID.isEmpty {
                            ListRow(
                                title: L("Go to album"),
                                systemImage: "square.stack",
                                action: { onAlbum(albumID) }
                            )
                        }
                        ListRow(title: L("Cancel"), systemImage: "xmark", action: { dismiss() })
                    }
                }
                .scrollClipDisabled()
            }
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .task(id: song.queueEntryID) {
            await localData.load()
        }
        .alert(L("Remove from Watch later?"), isPresented: $showWatchLaterConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmWatchLaterRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
        .fullScreenCover(isPresented: $showingPlaylistPicker) {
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
