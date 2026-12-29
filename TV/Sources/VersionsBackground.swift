import SwiftUI

struct VersionsBackground: View {
    let item: Item
    let reduceTransparency: Bool

    var body: some View {
        ZStack {
            EnglobedDesign.background
            if reduceTransparency {
                EnglobedDesign.opaqueSurface
            } else {
                RefonteArtworkView(
                    url: ArtURL.backdrop(item, height: 1080)
                        ?? ArtURL.still(item, height: 1080)
                        ?? ArtURL.poster(item, height: 1080),
                    systemImage: "photo",
                    targetSize: nil
                )
                .overlay {
                    EnglobedDesign.background.opacity(0.82)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
