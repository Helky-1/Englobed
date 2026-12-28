import SwiftUI

struct MusicRoadmapArtworkView: View {
    let item: Item
    var centersMetadata = false

    private let artworkSize = CGSize(width: 480, height: 480)

    private var metadataText: String {
        var parts: [String] = []
        if let artist = item.seriesName, !artist.isEmpty { parts.append(artist) }
        let title = item.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if let album = item.overview, !album.isEmpty {
            let normalizedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
            if normalizedAlbum.caseInsensitiveCompare(title) != .orderedSame {
                parts.append(album)
            }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(
            alignment: centersMetadata ? .center : .leading,
            spacing: EnglobedTheme.Design.space24
        ) {
            CachedImage(url: ArtURL.still(item, height: 1024), targetSize: artworkSize) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        EnglobedTheme.Design.opaqueSurface
                        Image(systemName: "music.note")
                            .font(EnglobedTheme.Design.icon(64))
                            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    }
                }
            }
            .frame(width: artworkSize.width, height: artworkSize.height)
            .clipShape(RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous))
            .shadow(color: .black.opacity(0.55), radius: 90, y: 40)
            .accessibilityHidden(true)

            VStack(
                alignment: centersMetadata ? .center : .leading,
                spacing: EnglobedTheme.Design.space8
            ) {
                Text(item.displayTitle)
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(centersMetadata ? .center : .leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !metadataText.isEmpty {
                    Text(metadataText)
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .multilineTextAlignment(centersMetadata ? .center : .leading)
                        .lineLimit(1)
                }
            }
            .frame(width: artworkSize.width)
        }
        .frame(width: artworkSize.width)
    }
}
