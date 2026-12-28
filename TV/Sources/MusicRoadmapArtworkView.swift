import SwiftUI

struct MusicRoadmapArtworkView: View {
    let item: Item
    var compact = false

    private var artworkSize: CGFloat {
        compact ? 320 : 560
    }

    private var metadataText: String {
        var parts: [String] = []
        if let artist = item.seriesName, !artist.isEmpty { parts.append(artist) }
        if let album = item.overview, !album.isEmpty { parts.append(album) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            CachedImage(
                url: ArtURL.still(item, height: compact ? 512 : 1024),
                targetSize: CGSize(width: artworkSize, height: artworkSize)
            ) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        EnglobedTheme.Design.opaqueSurface
                        Image(systemName: "music.note")
                            .font(EnglobedTheme.Design.icon(compact ? 48 : 64))
                            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    }
                }
            }
            .frame(width: artworkSize, height: artworkSize)
            .clipShape(RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous))
            .shadow(color: .black.opacity(0.55), radius: 90, y: 40)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                Text(item.displayTitle)
                    .font(EnglobedTheme.Design.font(compact ? .headline : .title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !metadataText.isEmpty {
                    Text(metadataText)
                        .font(EnglobedTheme.Design.font(compact ? .caption1 : .body))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: artworkSize, alignment: .leading)
        }
        .frame(width: artworkSize)
    }
}
