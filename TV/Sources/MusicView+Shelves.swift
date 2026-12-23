import SwiftUI
import YouTubeMusicKit

struct MusicSongOccurrence: Identifiable, Equatable {
    let song: MusicSong
    var id: String { song.queueEntryID }
}

// MARK: - Rayons, cartes et lignes du navigateur Music

/// Un rayon de la page Music : carrousel de collections, puis liste de titres.
struct MusicShelfRow: View {
    let shelf: MusicShelf
    let onPlaySong: (MusicSong, [MusicSong]) -> Void
    let onOpenCollection: (MusicCollection) -> Void
    let onSongMenu: (MusicSong) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            if !shelf.title.isEmpty {
                Text(shelf.title)
                    .font(Theme.font(Theme.xl, .semibold))
                    .pagePadding()
            }

            let collections = shelf.collections
            let songs = shelf.songs

            if !collections.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: Theme.px(16)) {
                        ForEach(collections, id: \.browseID) { collection in
                            MusicCollectionCard(collection: collection) {
                                onOpenCollection(collection)
                            }
                        }
                    }
                    .padding(.horizontal, pageMargin)
                }
            }

            if !songs.isEmpty {
                VStack(spacing: Theme.px(4)) {
                    ForEach(songs.enumerated(), id: \.element.queueEntryID) { _, song in
                        MusicSongRow(
                            song: song,
                            onPlay: {
                                guard let index = songs.firstIndex(where: {
                                    $0.queueEntryID == song.queueEntryID
                                }) else { return }
                                onPlaySong(song, Array(songs.dropFirst(index + 1)))
                            },
                            onMenu: { onSongMenu(song) }
                        )
                        .pagePadding()
                    }
                }
            }
        }
    }
}

/// Carte de collection (album, playlist, artiste, mix) : vignette carrée + titres.
struct MusicCollectionCard: View {
    let collection: MusicCollection
    let onOpen: () -> Void

    private static let width = Theme.px(168)

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                RemoteImage(url: URL(string: collection.thumbnailURL ?? ""), targetSize: CGSize(width: Self.width, height: Self.width))
                    .frame(width: Self.width, height: Self.width)
                    .clipShape(.rect(cornerRadius: Theme.px(8)))
                Text(collection.title)
                    .font(Theme.font(Theme.base, .medium))
                    .lineLimit(2)
                    .frame(width: Self.width, alignment: .leading)
                if let subtitle = collection.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .frame(width: Self.width, alignment: .leading)
                }
            }
        }
        .buttonStyle(CardStyle())
        .accessibilityLabel(Text(collection.title))
    }
}

/// Ligne de titre : vignette, titre, artistes / durée, bouton de menu trailing.
struct MusicSongRow: View {
    let song: MusicSong
    let onPlay: () -> Void
    let onMenu: () -> Void
    var onRemove: (() -> Void)? = nil

    private static let artSize = Theme.px(56)

    var body: some View {
        HStack(spacing: Theme.px(8)) {
            Button(action: onPlay) {
                HStack(spacing: Theme.px(12)) {
                    RemoteImage(url: URL(string: song.thumbnailURL ?? ""), targetSize: CGSize(width: Self.artSize, height: Self.artSize))
                        .frame(width: Self.artSize, height: Self.artSize)
                        .clipShape(.rect(cornerRadius: Theme.px(6)))
                    VStack(alignment: .leading, spacing: Theme.px(2)) {
                        Text(song.title)
                            .font(Theme.font(Theme.base, .medium))
                            .lineLimit(1)
                        Text(metaText)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                    Spacer(minLength: Theme.px(8))
                }
                .padding(.horizontal, Theme.px(12))
                .frame(height: Theme.px(72))
            }
            .buttonStyle(RowStyle())
            .accessibilityLabel(Text(L("Play %@", song.title)))

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "minus.circle")
                        .font(Theme.symbol(22))
                        .foregroundStyle(Theme.gray300)
                        .frame(width: Theme.px(48), height: Theme.px(48))
                }
                .buttonStyle(MusicMenuButtonStyle())
                .accessibilityLabel(Text(L("Remove from playlist")))
            }

            Button(action: onMenu) {
                Image(systemName: "ellipsis.circle")
                    .font(Theme.symbol(22))
                    .foregroundStyle(Theme.gray300)
                    .frame(width: Theme.px(48), height: Theme.px(48))
            }
            .buttonStyle(MusicMenuButtonStyle())
            .accessibilityLabel(Text(L("Actions for %@", song.title)))
        }
    }

    private var metaText: String {
        var parts: [String] = []
        if !song.artistsText.isEmpty { parts.append(song.artistsText) }
        if let album = song.album, !album.isEmpty { parts.append(album) }
        if let duration = song.durationText { parts.append(duration) }
        return parts.joined(separator: " • ")
    }
}

/// Grille des humeurs & genres (Explorer).
struct MoodGrid: View {
    let moods: [MusicMoodGenre]
    let onOpen: (MusicMoodGenre) -> Void

    private let columns = [GridItem(.adaptive(minimum: Theme.px(200), maximum: Theme.px(280)), spacing: Theme.px(12))]

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.px(12)) {
            ForEach(moods, id: \.browseID) { mood in
                Button { onOpen(mood) } label: {
                    Text(mood.title)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: Theme.px(56))
                        .padding(.horizontal, Theme.px(12))
                }
                .buttonStyle(MoodPillStyle())
            }
        }
        .pagePadding()
    }
}

private struct MoodPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .foregroundStyle(focused ? Color.white : Theme.gray200)
                .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .stroke(focused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                }
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

/// Bouton « … » trailing d'une ligne de titre : anneau au focus, discret sinon.
private struct MusicMenuButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .background(
                    focused ? Color.white.opacity(0.10) : Color.clear,
                    in: Circle()
                )
                .overlay {
                    if focused {
                        Circle()
                            .strokeBorder(Theme.ring, lineWidth: Theme.ringWidth)
                            .padding(-(Theme.ringWidth + Theme.ringOffset))
                    }
                }
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
