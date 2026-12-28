import SwiftUI
import YouTubeMusicKit

struct MusicSongOccurrence: Identifiable, Equatable {
    let song: MusicSong
    var id: String { song.queueEntryID }
}

enum MusicShelfSongLayout {
    case list
    case horizontalGrid
}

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
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                if !shelf.title.isEmpty {
                    Text(shelf.title)
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .pagePadding()
                }

                if !collections.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: EnglobedTheme.Design.columnSpacing) {
                            ForEach(collections, id: \.browseID) { collection in
                                MusicCollectionCard(collection: collection) {
                                    onOpenCollection(collection)
                                }
                            }
                        }
                        .padding(.vertical, EnglobedTheme.Design.space24)
                    }
                    .scrollClipDisabled()
                    .focusSection()
                }

                if !songs.isEmpty {
                    switch songLayout {
                    case .list:
                        VStack(spacing: EnglobedTheme.Design.space16) {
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

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: EnglobedTheme.Design.columnSpacing) {
                ForEach(songs, id: \.queueEntryID) { song in
                    MusicSongCard(song: song, onPlay: { play(song) })
                }
            }
            .padding(.vertical, EnglobedTheme.Design.space24)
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

struct MusicCollectionCard: View {
    let collection: MusicCollection
    let onOpen: () -> Void

    var body: some View {
        MediaCard(
            title: collection.title,
            subtitle: collection.subtitle ?? "",
            systemImage: systemImage,
            artworkURL: collection.thumbnailURL.flatMap(URL.init(string:)),
            shape: collection.kind == .artist ? .artistCircle : .square11,
            width: EnglobedTheme.Design.gridWidth6,
            accessibilityLabelText: accessibilityLabel,
            action: onOpen
        )
    }

    private var systemImage: String {
        collection.kind == .artist ? "person.crop.circle" : "music.note"
    }

    private var accessibilityLabel: String {
        guard let kindLabel else { return collection.title }
        return L("%@: %@", kindLabel, collection.title)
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

struct MusicSongRow: View {
    let song: MusicSong
    var trackNumber: Int? = nil
    let onPlay: () -> Void
    var onMenu: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil

    @Environment(\.musicSongMenuPresented) private var menuPresented
    @Environment(\.musicSongMenuController) private var menuController

    private static let artSize = CGFloat(84)

    var body: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            ListRow(
                title: song.title,
                subtitle: metaText,
                metadata: song.durationText,
                titleLineLimit: 1,
                subtitleLineLimit: 1,
                artworkURL: song.thumbnailURL.flatMap(URL.init(string:)),
                artworkSize: CGSize(width: Self.artSize, height: Self.artSize),
                artworkFallbackSystemImage: "music.note",
                leadingText: trackNumber.map { "\($0)." },
                action: open
            )
            .frame(maxWidth: .infinity)
            .focusedValue(\.musicSong, song)
            .accessibilityLabel(Text(L("Play %@", song.title)))
            .accessibilityAction(named: Text(L("Actions for %@", song.title))) {
                showMenu()
            }

            if let onRemove {
                CircleGlassButton(
                    label: L("Remove from playlist"),
                    systemImage: "minus.circle",
                    appearance: .plain,
                    size: 68,
                    action: onRemove
                )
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
    var showsProgress = true

    var body: some View {
        ZStack {
            Capsule()
                .fill(EnglobedTheme.Design.opaqueSurface)
            Capsule()
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
            HStack(spacing: EnglobedTheme.Design.space16) {
                if showsProgress {
                    ProgressView()
                }
                Text(title)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .padding(.vertical, EnglobedTheme.Design.space16)
        }
        .accessibilityElement(children: .combine)
    }
}

struct MoodGrid: View {
    let moods: [MusicMoodGenre]
    let onOpen: (MusicMoodGenre) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            SectionPills(
                items: moods.map {
                    SectionPills.Item(id: $0.browseID, title: $0.title)
                },
                selectedID: nil,
                onSelect: { id in
                    guard let mood = moods.first(where: { $0.browseID == id }) else { return }
                    onOpen(mood)
                }
            )
            .padding(.vertical, EnglobedTheme.Design.space8)
        }
        .scrollClipDisabled()
        .pagePadding()
        .focusSection()
    }
}
