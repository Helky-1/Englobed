import SwiftUI
import YouTubeMusicKit

struct MusicStatisticsView: View {
    private static let visibleTopSongCount = 6
    private static let visibleTopArtistCount = 3

    let statistics: YouTubeLocalStatistics
    let onPlaySong: (MusicSong, [MusicSong]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.sectionSpacing) {
            if statistics.isEmpty {
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("No local statistics yet.")
                )
                .pagePadding()
                Text(L("Play Music titles or add favorites to create local statistics and mixes."))
                    .font(MediaTheme.font(.metadata))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .pagePadding()
            } else {
                if !statistics.topSongs.isEmpty {
                    sectionTitle(L("Top titles"))
                    MusicSongHorizontalGrid(
                        songs: Array(statistics.topSongs.prefix(Self.visibleTopSongCount).map { $0.song }),
                        onPlaySong: onPlaySong
                    )
                }

                if !statistics.topArtists.isEmpty {
                    sectionTitle(L("Top artists"))
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: MediaTheme.cardSpacing) {
                            ForEach(Array(statistics.topArtists.prefix(Self.visibleTopArtistCount)), id: \.id) { artist in
                                let mix = mix(for: artist)
                                MusicCollectionCard(
                                    collection: MusicCollection(
                                        browseID: mix?.id ?? artist.id,
                                        title: artist.name,
                                        subtitle: L("%ld titles", artist.songCount),
                                        kind: .artist,
                                        thumbnailURL: mix?.songs.first?.thumbnailURL
                                    )
                                ) {
                                    play(mix)
                                }
                            }
                        }
                        .padding(.horizontal, pageMargin)
                        .padding(.vertical, MediaTheme.focusReserve)
                    }
                    .scrollClipDisabled()
                    .focusSection()
                }

                if !statistics.mixes.isEmpty {
                    sectionTitle(L("Your mixes"))
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: MediaTheme.cardSpacing) {
                            ForEach(statistics.mixes, id: \.id) { mix in
                                MusicCollectionCard(
                                    collection: MusicCollection(
                                        browseID: mix.id,
                                        title: title(for: mix.kind),
                                        subtitle: L("%ld titles", mix.songs.count),
                                        kind: .unknown,
                                        thumbnailURL: mix.songs.first?.thumbnailURL
                                    )
                                ) {
                                    play(mix)
                                }
                            }
                        }
                        .padding(.horizontal, pageMargin)
                        .padding(.vertical, MediaTheme.focusReserve)
                    }
                    .scrollClipDisabled()
                    .focusSection()
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(MediaTheme.font(.sectionTitle, .semibold))
            .foregroundStyle(MediaTheme.textPrimary)
            .pagePadding()
    }

    private func mix(for artist: YouTubeLocalArtistStatistic) -> YouTubeLocalMix? {
        statistics.mixes.first { mix in
            if case let .artist(name) = mix.kind {
                return name == artist.name
            }
            return false
        }
    }

    private func title(for kind: YouTubeLocalMixKind) -> String {
        switch kind {
        case .history: return L("History mix")
        case .favorites: return L("Favorites mix")
        case .artist(let name): return L("%@ mix", name)
        }
    }

    private func play(_ mix: YouTubeLocalMix?) {
        guard let mix, let first = mix.songs.first else { return }
        onPlaySong(first, Array(mix.songs.dropFirst()))
    }
}
