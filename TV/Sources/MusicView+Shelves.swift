import SwiftUI
import YouTubeMusicKit

struct MusicSongOccurrence: Identifiable, Equatable {
    let song: MusicSong
    var id: String { song.queueEntryID }
}

// MARK: - Rayons, cartes et lignes du navigateur Music

enum MusicShelfSongLayout {
    case list
    case horizontalGrid
}

/// Un rayon de la page Music : carrousel de collections, puis liste de titres.
struct MusicShelfRow: View {
    let shelf: MusicShelf
    let onPlaySong: (MusicSong, [MusicSong]) -> Void
    let onOpenCollection: (MusicCollection) -> Void
    var songLayout: MusicShelfSongLayout = .list

    var body: some View {
        let collections = shelf.collections
        let songs = shelf.songs

        if collections.isEmpty, songs.isEmpty {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                if !shelf.title.isEmpty {
                    Text(shelf.title)
                        .font(MediaTheme.font(.sectionTitle, .semibold))
                        .foregroundStyle(MediaTheme.textPrimary)
                        .pagePadding()
                }

                if !collections.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: MediaTheme.cardSpacing) {
                            ForEach(collections, id: \.browseID) { collection in
                                MusicCollectionCard(collection: collection) {
                                    onOpenCollection(collection)
                                }
                            }
                        }
                        .padding(.horizontal, pageMargin)
                        .padding(.vertical, MediaTheme.focusReserve)
                    }
                    .scrollClipDisabled()
                }

                if !songs.isEmpty {
                    switch songLayout {
                    case .list:
                        VStack(spacing: MediaTheme.contentSpacing) {
                            ForEach(songs, id: \.queueEntryID) { song in
                                MusicSongRow(
                                    song: song,
                                    onPlay: { play(song, in: songs) }
                                )
                                .pagePadding()
                            }
                        }
                    case .horizontalGrid:
                        MusicSongHorizontalGrid(
                            songs: songs,
                            onPlaySong: onPlaySong
                        )
                    }
                }
            }
        }
    }

    private func play(_ song: MusicSong, in songs: [MusicSong]) {
        guard let index = songs.firstIndex(where: {
            $0.queueEntryID == song.queueEntryID
        }) else { return }
        onPlaySong(song, Array(songs.dropFirst(index + 1)))
    }
}

struct MusicSongHorizontalGrid: View {
    let songs: [MusicSong]
    let onPlaySong: (MusicSong, [MusicSong]) -> Void

    private let rows = Array(
        repeating: GridItem(.flexible(minimum: MediaTheme.songRowHeight), spacing: MediaTheme.contentSpacing),
        count: 2
    )

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: rows, spacing: MediaTheme.contentSpacing) {
                ForEach(songs, id: \.queueEntryID) { song in
                    MusicSongRow(
                        song: song,
                        onPlay: { play(song) }
                    )
                    .frame(width: MediaTheme.songCardWidth)
                }
            }
            .padding(.horizontal, pageMargin)
            .padding(.vertical, MediaTheme.focusReserve)
        }
        .scrollClipDisabled()
        .focusSection()
    }

    private func play(_ song: MusicSong) {
        guard let index = songs.firstIndex(where: {
            $0.queueEntryID == song.queueEntryID
        }) else { return }
        onPlaySong(song, Array(songs.dropFirst(index + 1)))
    }
}

/// Carte de collection (album, playlist, artiste, mix) : vignette carrée + titres.
struct MusicCollectionCard: View {
    let collection: MusicCollection
    let onOpen: () -> Void

    private static let width = MediaTheme.collectionArtworkSize

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                ZStack(alignment: .topLeading) {
                    RemoteImage(
                        url: collection.thumbnailURL.flatMap(URL.init(string:)),
                        targetSize: CGSize(width: Self.width, height: Self.width)
                    )
                    .frame(width: Self.width, height: Self.width)
                    if let kindLabel {
                        Text(kindLabel)
                            .font(MediaTheme.font(.metadata, .medium))
                            .foregroundStyle(MediaTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.72), in: .rect(cornerRadius: MediaTheme.badgeCornerRadius))
                            .padding(MediaTheme.compactSpacing)
                    }
                }
                .frame(width: Self.width, height: Self.width)
                .clipShape(.rect(cornerRadius: MediaTheme.cardCornerRadius))
                Text(collection.title)
                    .font(MediaTheme.font(.body, .medium))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .lineLimit(2)
                    .frame(width: Self.width, height: 72, alignment: .topLeading)
                Text(collection.subtitle ?? "")
                    .font(MediaTheme.font(.metadata))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .lineLimit(1)
                    .frame(width: Self.width, height: 30, alignment: .leading)
            }
        }
        .buttonStyle(MediaCardStyle())
        .frame(width: Self.width)
        .accessibilityLabel(Text(collection.title))
    }

    private var kindLabel: String? {
        switch collection.kind {
        case .album: return L("Go to album")
        case .playlist: return L("Playlist")
        case .artist: return L("Artist")
        case .station, .unknown: return nil
        }
    }
}

/// Ligne de titre : vignette, titre, artistes / durée, menu par appui long.
struct MusicSongRow: View {
    let song: MusicSong
    var trackNumber: Int? = nil
    let onPlay: () -> Void
    var onMenu: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil

    @Environment(\.musicSongMenuPresented) private var menuPresented
    @Environment(\.musicSongMenuController) private var menuController

    private static let artSize = MediaTheme.songArtworkSize

    var body: some View {
        HStack(spacing: MediaTheme.compactSpacing) {
            if let trackNumber {
                Text(verbatim: "\(trackNumber).")
                    .font(MediaTheme.font(.metadata, .medium))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .monospacedDigit()
                    .frame(minWidth: 36, alignment: .trailing)
                    .accessibilityHidden(true)
            }
            Button(action: open) {
                HStack(spacing: MediaTheme.contentSpacing) {
                    RemoteImage(
                        url: song.thumbnailURL.flatMap(URL.init(string:)),
                        targetSize: CGSize(width: Self.artSize, height: Self.artSize)
                    )
                    .frame(width: Self.artSize, height: Self.artSize)
                    .clipShape(.rect(cornerRadius: MediaTheme.badgeCornerRadius))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                        Text(song.title)
                            .font(MediaTheme.font(.body, .medium))
                            .foregroundStyle(MediaTheme.textPrimary)
                            .lineLimit(1)
                        Text(metaText)
                            .font(MediaTheme.font(.metadata))
                            .foregroundStyle(MediaTheme.textTertiary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(song.durationText ?? "")
                        .font(MediaTheme.font(.metadata, .medium))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .monospacedDigit()
                        .frame(minWidth: 64, height: 30, alignment: .trailing)
                }
                .padding(.horizontal, MediaTheme.contentSpacing)
                .frame(maxWidth: .infinity, minHeight: MediaTheme.songRowHeight)
            }
            .buttonStyle(MediaRowStyle())
            .focusedValue(\.musicSong, song)
            .accessibilityLabel(Text(L("Play %@", song.title)))
            .accessibilityAction(named: Text(L("Actions for %@", song.title))) {
                showMenu()
            }

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "minus.circle")
                        .font(MediaTheme.mediaSymbol(24))
                        .foregroundStyle(MediaTheme.textSecondary)
                        .frame(width: MediaTheme.controlHeight, height: MediaTheme.controlHeight)
                }
                .buttonStyle(MusicMenuButtonStyle())
                .accessibilityLabel(Text(L("Remove from playlist")))
            }
        }
    }

    private var metaText: String {
        var parts: [String] = []
        if !song.artistsText.isEmpty { parts.append(song.artistsText) }
        if let album = song.album, !album.isEmpty { parts.append(album) }
        return parts.joined(separator: " • ")
    }

    private func showMenu() {
        if let onMenu {
            onMenu()
        } else {
            menuController?.open(song)
        }
    }

    private func open() {
        guard !menuPresented else { return }
        onPlay()
    }
}

struct MusicLoadingNotice: View {
    let title: String

    var body: some View {
        MediaNoticeView(title: title, showsProgress: true)
    }
}

/// Grille des humeurs & genres (Explorer).
struct MoodGrid: View {
    let moods: [MusicMoodGenre]
    let onOpen: (MusicMoodGenre) -> Void

    private let columns = [GridItem(.adaptive(minimum: 300, maximum: 420), spacing: MediaTheme.contentSpacing)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: MediaTheme.contentSpacing) {
            ForEach(moods, id: \.browseID) { mood in
                Button { onOpen(mood) } label: {
                    Text(mood.title)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
        }
        .pagePadding()
    }
}

/// Bouton « … » trailing d'une ligne de titre : anneau au focus, discret sinon.
private struct MusicMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .background(
                    focused ? MediaTheme.surfaceElevated : MediaTheme.surface,
                    in: Circle()
                )
                .mediaFocus(.button, cornerRadius: MediaTheme.controlHeight / 2)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
