import SwiftUI

struct MusicNowPlayingArtworkView: View {
    let item: Item
    var compact = false

    private var artworkSize: CGFloat {
        compact ? MediaTheme.nowPlayingCompactArtworkSize : MediaTheme.nowPlayingArtworkSize
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            CachedImage(
                url: ArtURL.still(item, height: 512),
                targetSize: CGSize(width: artworkSize, height: artworkSize)
            ) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        MediaTheme.surface
                        Image(systemName: "music.note")
                            .font(MediaTheme.symbol(compact ? 48 : 64, weight: .regular))
                            .foregroundStyle(MediaTheme.textTertiary)
                    }
                }
            }
            .frame(width: artworkSize, height: artworkSize)
            .clipShape(.rect(cornerRadius: MediaTheme.cardCornerRadius))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                Text(item.displayTitle)
                    .font(
                        MediaTheme.font(
                            compact ? .sectionTitle : .nowPlayingTitle,
                            .semibold
                        )
                    )
                    .foregroundStyle(MediaTheme.textPrimary)
                    .lineLimit(2)
                if let artist = item.seriesName, !artist.isEmpty {
                    Text(artist)
                        .font(MediaTheme.font(.body, .medium))
                        .foregroundStyle(MediaTheme.textSecondary)
                        .lineLimit(1)
                }
                if let album = item.overview, !album.isEmpty {
                    Text(album)
                        .font(MediaTheme.font(.metadata))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .lineLimit(1)
                }
            }
            .frame(width: artworkSize, alignment: .leading)
        }
        .frame(width: artworkSize)
    }
}
