import EnglobeDCore
import IPTVKit
import SwiftUI

/// Logo de chaîne (URL absolue), sinon tuile teintée + initiales (cadre fixe).
struct ChannelLogo: View {
    let channel: Item
    /// Taille d’affichage pour downsample ImageIO (évite bitmaps plein écran en grille).
    var targetSize: CGSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        ZStack {
            fallbackTile
            if let url = logoURL {
                CachedImage(url: url, targetSize: targetSize) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit().padding(Theme.px(6))
                    case .failure, .empty:
                        Color.clear
                    }
                }
            }
        }
        .frame(width: targetSize.width, height: targetSize.height)
        .clipShape(.rect(cornerRadius: Theme.px(8)))
    }

    private var logoURL: URL? {
        ArtURL.poster(channel, height: 180)
            ?? IPTVLogoURL.resolve(channel.tag("Primary"))
    }

    private var fallbackTile: some View {
        let name = channel.name ?? ""
        let hue = ChannelLogoTint.hue(forName: name)
        let initials = channel.channelNumber
            ?? String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
        return ZStack {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                .fill(Color(hue: hue, saturation: 0.42, brightness: 0.28))
            Text(initials.isEmpty ? "?" : String(initials.prefix(3)))
                .font(Theme.font(Theme.base, .semibold))
                .foregroundStyle(Theme.gray200)
        }
    }
}
