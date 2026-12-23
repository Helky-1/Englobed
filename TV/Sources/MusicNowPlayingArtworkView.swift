import SwiftUI

struct MusicNowPlayingArtworkView: View {
    let item: Item

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(20)) {
            CachedImage(
                url: ArtURL.still(item, height: 512),
                targetSize: CGSize(width: Theme.px(360), height: Theme.px(360))
            ) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        Theme.gray900
                        Image(systemName: "music.note")
                            .font(Theme.symbol(64, weight: .regular))
                            .foregroundStyle(Theme.gray400)
                    }
                }
            }
            .frame(width: Theme.px(360), height: Theme.px(360))
            .clipShape(.rect(cornerRadius: Theme.px(16)))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Theme.px(8)) {
                Text(item.displayTitle)
                    .font(Theme.font(Theme.xl3, .bold))
                    .lineLimit(2)
                if let artist = item.seriesName, !artist.isEmpty {
                    Text(artist)
                        .font(Theme.font(Theme.xl, .medium))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(2)
                }
                if let album = item.overview, !album.isEmpty {
                    Text(album)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(2)
                }
            }
            .frame(width: Theme.px(360), alignment: .leading)
        }
        .frame(width: Theme.px(360))
    }
}
