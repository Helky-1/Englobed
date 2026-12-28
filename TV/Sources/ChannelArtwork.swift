import EnglobeDCore
import IPTVKit
import SwiftUI

enum ChannelArtwork {
    static func url(for item: Item) -> URL? {
        ArtURL.poster(item, height: 512)
            ?? IPTVLogoURL.resolve(item.tag("Primary"))
    }

    static func placeholderColor(for name: String) -> Color {
        let hue = ChannelLogoTint.hue(forName: name)
        return Color(hue: hue, saturation: 0.42, brightness: 0.28)
    }
}
