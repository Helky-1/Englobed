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
            spacing: EnglobedDesign.space24
        ) {
            CachedImage(url: ArtURL.still(item, height: 1024), targetSize: artworkSize) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        EnglobedDesign.opaqueSurface
                        Image(systemName: "music.note")
                            .font(EnglobedDesign.icon(64))
                            .foregroundStyle(EnglobedDesign.tertiaryText)
                    }
                }
            }
            .frame(width: artworkSize.width, height: artworkSize.height)
            .clipShape(RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius, style: .continuous))
            .shadow(color: .black.opacity(0.55), radius: 90, y: 40)
            .accessibilityHidden(true)

            VStack(
                alignment: centersMetadata ? .center : .leading,
                spacing: EnglobedDesign.space8
            ) {
                Text(item.displayTitle)
                    .font(EnglobedDesign.font(.title3, .bold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .multilineTextAlignment(centersMetadata ? .center : .leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !metadataText.isEmpty {
                    Text(metadataText)
                        .font(EnglobedDesign.font(.body))
                        .foregroundStyle(EnglobedDesign.secondaryText)
                        .multilineTextAlignment(centersMetadata ? .center : .leading)
                        .lineLimit(1)
                }
            }
            .frame(width: artworkSize.width)
        }
        .frame(width: artworkSize.width)
    }
}
