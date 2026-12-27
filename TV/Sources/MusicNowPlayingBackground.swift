import EnglobeDCore
import SwiftUI

struct MusicNowPlayingBackground: View {
    let item: Item
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.performanceProfile) private var performanceProfile

    var body: some View {
        ZStack {
            MediaTheme.background
            if performanceProfile.washBlur && !reduceMotion && !reduceTransparency {
                CachedImage(
                    url: ArtURL.still(item, height: 256),
                    targetSize: CGSize(
                        width: MediaTheme.nowPlayingArtworkSize,
                        height: MediaTheme.nowPlayingArtworkSize
                    )
                ) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Color.clear
                    }
                }
                .blur(radius: 105)
                .opacity(0.18)
            }
            LinearGradient(
                colors: [Color.black.opacity(0.32), MediaTheme.background.opacity(0.94)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
