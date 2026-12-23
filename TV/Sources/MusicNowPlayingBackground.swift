import EnglobeDCore
import SwiftUI

struct MusicNowPlayingBackground: View {
    let item: Item
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.performanceProfile) private var performanceProfile

    var body: some View {
        ZStack {
            Theme.background
            if performanceProfile.washBlur && !reduceMotion {
                CachedImage(
                    url: ArtURL.still(item, height: 256),
                    targetSize: CGSize(width: Theme.px(256), height: Theme.px(256))
                ) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Color.clear
                    }
                }
                .blur(radius: Theme.px(70))
                .opacity(0.24)
            }
            LinearGradient(
                colors: [Color.black.opacity(0.32), Theme.background.opacity(0.94)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
