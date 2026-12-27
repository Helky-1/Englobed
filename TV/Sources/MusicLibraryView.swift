import SwiftUI
import YouTubeMusicKit

struct MusicLibraryView: View {
    let onPlaySong: (MusicSong, [MusicSong]) -> Void
    var onSongMenu: ((MusicSong) -> Void)? = nil
    let onCreatePlaylist: () -> Void

    @Environment(\.musicSongMenuController) private var menuController
    @Environment(\.openRoute) private var openRoute
    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var libraryScope
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var favoritesStore = MusicFavoritesStore.shared
    @State private var playlistsStore = MusicPlaylistsStore.shared
    @State private var selectedPlaylistID: String?
    @State private var showDeleteConfirmation = false
    @State private var failureMessage: String?
    @State private var restoredPlaylistID: String?
    @State private var restoredSongID: String?
    @State private var focusRestorePending = false

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.railSpacing) {
            if localData.loadFailed {
                YouTubeInlineErrorView(
                    message: L("Local data couldn't be loaded."),
                    onRetry: retryLocalData,
                    showsOfflineState: false
                )
                .pagePadding()
            } else if !localData.isLoaded {
                MediaLoadingView(kind: .songRow)
                    .pagePadding()
            } else if let playlist = selectedPlaylist {
                playlistDetail(playlist)
            } else {
                libraryOverview
            }
            if let failureMessage {
                Text(failureMessage)
                    .font(MediaTheme.font(.body))
                    .foregroundStyle(MediaTheme.error)
                    .padding(MediaTheme.contentSpacing)
                    .background(MediaTheme.surface, in: .rect(cornerRadius: MediaTheme.rowCornerRadius))
                    .pagePadding()
            }
        }
        .focusScope(libraryScope)
        .onChange(of: isActive) { _, active in
            guard !active else { return }
            showDeleteConfirmation = false
            failureMessage = nil
        }
        .task {
            await playlistsStore.load()
        }
        .alert(L("Delete playlist?"), isPresented: $showDeleteConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive) {
                guard let selectedPlaylistID else { return }
                let deletedID = selectedPlaylistID
                let nextPlaylistID = YouTubeMusicPlaylistPolicy.focusPlaylistID(
                    afterRemoving: deletedID,
                    from: playlistsStore.playlists
                )
                Task {
                    let succeeded = await playlistsStore.delete(deletedID)
                    if succeeded {
                        restoredPlaylistID = nextPlaylistID
                        restoredSongID = nil
                        focusRestorePending = true
                        self.selectedPlaylistID = nil
                        if isActive { resetFocus(in: libraryScope) }
                    } else if isActive {
                        failureMessage = L("Couldn't save the playlist.")
                    }
                }
            }
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private func retryLocalData() {
        Task { await localData.load() }
    }

    private func showMenu(for song: MusicSong) {
        if let onSongMenu {
            onSongMenu(song)
        } else {
            menuController?.open(song)
        }
    }

    private var selectedPlaylist: YouTubeMusicPlaylist? {
        guard let selectedPlaylistID else { return nil }
        return playlistsStore.playlist(id: selectedPlaylistID)
    }

    private var savedAlbums: [YouTubeMusicSavedCollection] {
        localData.savedCollections.filter { $0.kind == .album }
    }

    private var savedPlaylists: [YouTubeMusicSavedCollection] {
        localData.savedCollections.filter { $0.kind == .playlist }
    }

    private var savedArtists: [YouTubeMusicSavedCollection] {
        localData.savedCollections.filter { $0.kind == .artist }
    }

    private var statistics: YouTubeLocalStatistics {
        YouTubeLocalStatisticsPolicy.make(
            history: localData.history,
            favorites: localData.favorites
        )
    }

    private func open(savedCollection: YouTubeMusicSavedCollection) {
        openRoute(.musicCollection(MusicCollectionRef(from: savedCollection.collection)))
    }

    private var libraryOverview: some View {
        VStack(alignment: .leading, spacing: MediaTheme.cardSpacing) {
            MusicStatisticsView(statistics: statistics, onPlaySong: onPlaySong)

            HStack {
                Text(L("Favourites"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                Spacer()
                Button(L("New playlist"), systemImage: "plus", action: onCreatePlaylist)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .prefersDefaultFocus(
                        focusRestorePending && restoredPlaylistID == nil,
                        in: libraryScope
                    )
            }
            .pagePadding()

            let songs = favoritesStore.songs
            if songs.isEmpty {
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("Nothing to show yet.")
                )
                .pagePadding()
            } else {
                ForEach(songs, id: \.videoID) { song in
                    MusicSongRow(
                        song: song,
                        onPlay: {
                            guard let index = songs.firstIndex(where: { $0.videoID == song.videoID }) else { return }
                            onPlaySong(song, Array(songs.dropFirst(index + 1)))
                        },
                        onMenu: { showMenu(for: song) }
                    )
                    .pagePadding()
                }
            }

            Text(L("Local playlists"))
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
                .pagePadding()
            if playlistsStore.playlists.isEmpty {
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("Nothing to show yet.")
                )
                .pagePadding()
            } else {
                ForEach(playlistsStore.playlists, id: \.id) { playlist in
                    Button {
                        selectedPlaylistID = playlist.id
                        failureMessage = nil
                        focusRestorePending = false
                    } label: {
                        HStack {
                            Text(playlist.title)
                                .lineLimit(1)
                            Spacer()
                            Text(L("%ld titles", playlist.songs.count))
                                .foregroundStyle(MediaTheme.textTertiary)
                        }
                        .padding(.horizontal, MediaTheme.controlHorizontalPadding)
                        .frame(minHeight: 84)
                    }
                    .buttonStyle(MediaRowStyle())
                    .prefersDefaultFocus(
                        focusRestorePending && playlist.id == restoredPlaylistID,
                        in: libraryScope
                    )
                    .pagePadding()
                }
            }

            MusicSavedCollectionsSectionView(
                title: L("Saved albums"),
                collections: savedAlbums,
                onOpen: open(savedCollection:)
            )
            MusicSavedCollectionsSectionView(
                title: L("Saved playlists"),
                collections: savedPlaylists,
                onOpen: open(savedCollection:)
            )
            MusicSavedCollectionsSectionView(
                title: L("Saved artists"),
                collections: savedArtists,
                onOpen: open(savedCollection:)
            )
        }
    }

    private func playlistDetail(_ playlist: YouTubeMusicPlaylist) -> some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            HStack(spacing: MediaTheme.contentSpacing) {
                Button(L("Back"), systemImage: "chevron.backward") {
                    selectedPlaylistID = nil
                    failureMessage = nil
                    focusRestorePending = false
                    restoredPlaylistID = nil
                    restoredSongID = nil
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .prefersDefaultFocus(
                    focusRestorePending && restoredSongID == nil,
                    in: libraryScope
                )
                Text(playlist.title)
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button(L("Play all"), systemImage: "play.fill") {
                    guard let first = playlist.songs.first else { return }
                    onPlaySong(first, Array(playlist.songs.dropFirst()))
                }
                .buttonStyle(MediaButtonStyle(kind: .primary))
                .disabled(playlist.songs.isEmpty)
                .prefersDefaultFocus(!playlist.songs.isEmpty, in: libraryScope)
                Button(L("Remove"), systemImage: "trash") {
                    showDeleteConfirmation = true
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
            .pagePadding()
            .focusSection()

            if playlist.songs.isEmpty {
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("Nothing to show yet.")
                )
                .pagePadding()
            } else {
                ForEach(playlist.songs, id: \.queueEntryID) { song in
                    MusicSongRow(
                        song: song,
                        onPlay: {
                            guard let index = playlist.songs.firstIndex(where: {
                                $0.queueEntryID == song.queueEntryID
                            }) else { return }
                            onPlaySong(song, Array(playlist.songs.dropFirst(index + 1)))
                        },
                        onMenu: { showMenu(for: song) },
                        onRemove: {
                            let nextSongID = YouTubeMusicPlaylistPolicy.focusSongID(
                                afterRemoving: song.queueEntryID,
                                from: playlist
                            )
                            Task {
                                let succeeded = await playlistsStore.remove(
                                    queueEntryID: song.queueEntryID,
                                    from: playlist.id
                                )
                                if succeeded {
                                    restoredSongID = nextSongID
                                    restoredPlaylistID = playlist.id
                                    focusRestorePending = true
                                    if isActive { resetFocus(in: libraryScope) }
                                } else if isActive {
                                    failureMessage = L("Couldn't save the playlist.")
                                }
                            }
                        }
                    )
                    .prefersDefaultFocus(
                        focusRestorePending && song.queueEntryID == restoredSongID,
                        in: libraryScope
                    )
                    .pagePadding()
                }
            }
        }
    }
}
