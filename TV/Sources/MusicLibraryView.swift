import SwiftUI
import YouTubeMusicKit

struct MusicLibraryView: View {
    let onPlaySong: (MusicSong, [MusicSong]) -> Void
    let onSongMenu: (MusicSong) -> Void
    let onCreatePlaylist: () -> Void

    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var libraryScope
    @State private var favoritesStore = MusicFavoritesStore.shared
    @State private var playlistsStore = MusicPlaylistsStore.shared
    @State private var selectedPlaylistID: String?
    @State private var showDeleteConfirmation = false
    @State private var failureMessage: String?
    @State private var restoredPlaylistID: String?
    @State private var restoredSongID: String?
    @State private var focusRestorePending = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(20)) {
            if let playlist = selectedPlaylist {
                playlistDetail(playlist)
            } else {
                libraryOverview
            }
            if let failureMessage {
                Text(failureMessage)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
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

    private var selectedPlaylist: YouTubeMusicPlaylist? {
        guard let selectedPlaylistID else { return nil }
        return playlistsStore.playlist(id: selectedPlaylistID)
    }

    private var libraryOverview: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            HStack {
                Text(L("Favourites"))
                    .font(Theme.font(Theme.xl, .semibold))
                Spacer()
                Button(L("New playlist"), systemImage: "plus", action: onCreatePlaylist)
                    .buttonStyle(SoftPillStyle())
                    .prefersDefaultFocus(
                        focusRestorePending && restoredPlaylistID == nil,
                        in: libraryScope
                    )
            }
            .pagePadding()

            let songs = favoritesStore.songs
            if songs.isEmpty {
                Text(L("Nothing to show yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .pagePadding()
            } else {
                ForEach(songs, id: \.videoID) { song in
                    MusicSongRow(
                        song: song,
                        onPlay: {
                            guard let index = songs.firstIndex(where: { $0.videoID == song.videoID }) else { return }
                            onPlaySong(song, Array(songs.dropFirst(index + 1)))
                        },
                        onMenu: { onSongMenu(song) }
                    )
                    .pagePadding()
                }
            }

            Text(L("Playlists"))
                .font(Theme.font(Theme.xl, .semibold))
                .pagePadding()
            if playlistsStore.playlists.isEmpty {
                Text(L("Nothing to show yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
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
                                .foregroundStyle(Theme.gray400)
                        }
                        .padding(.horizontal, Theme.px(16))
                        .frame(height: Theme.px(56))
                    }
                    .buttonStyle(RowStyle())
                    .prefersDefaultFocus(
                        focusRestorePending && playlist.id == restoredPlaylistID,
                        in: libraryScope
                    )
                    .pagePadding()
                }
            }
        }
    }

    private func playlistDetail(_ playlist: YouTubeMusicPlaylist) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack(spacing: Theme.px(12)) {
                Button(L("Back"), systemImage: "chevron.backward") {
                    selectedPlaylistID = nil
                    failureMessage = nil
                    focusRestorePending = false
                    restoredPlaylistID = nil
                    restoredSongID = nil
                }
                .buttonStyle(SoftPillStyle())
                .prefersDefaultFocus(
                    focusRestorePending && restoredSongID == nil,
                    in: libraryScope
                )
                Text(playlist.title)
                    .font(Theme.font(Theme.xl, .semibold))
                    .lineLimit(1)
                Spacer()
                Button(L("Play all"), systemImage: "play.fill") {
                    guard let first = playlist.songs.first else { return }
                    onPlaySong(first, Array(playlist.songs.dropFirst()))
                }
                .buttonStyle(SoftPillStyle())
                .disabled(playlist.songs.isEmpty)
                Button(L("Remove"), systemImage: "trash") {
                    showDeleteConfirmation = true
                }
                .buttonStyle(SoftPillStyle())
            }
            .pagePadding()
            .focusSection()

            if playlist.songs.isEmpty {
                Text(L("Nothing to show yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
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
                        onMenu: { onSongMenu(song) },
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
