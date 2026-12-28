import EnglobeDCore
import IPTVKit
import SwiftUI

/// Logo de chaîne (URL absolue), sinon tuile teintée (cadre fixe).
struct ChannelLogo: View {
    let channel: Item
    /// Taille d’affichage pour downsample ImageIO (évite bitmaps plein écran en grille).
    var targetSize: CGSize = CGSize(width: 160, height: 90)

    var body: some View {
        ZStack {
            fallbackTile
            if let url = ChannelArtwork.url(for: channel) {
                CachedImage(url: url, targetSize: targetSize) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit().padding(EnglobedTheme.Design.space8)
                    case .failure, .empty:
                        Color.clear
                    }
                }
            }
        }
        .frame(width: targetSize.width, height: targetSize.height)
        .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
    }

    private var fallbackTile: some View {
        RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius, style: .continuous)
            .fill(ChannelArtwork.placeholderColor(for: channel.name ?? ""))
    }
}
