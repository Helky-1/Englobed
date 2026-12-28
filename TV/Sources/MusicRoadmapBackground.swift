import EnglobeDCore
import SwiftUI

struct MusicRoadmapBackground: View {
    let item: Item

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.performanceProfile) private var performanceProfile

    var body: some View {
        ZStack {
            EnglobedTheme.Design.background
            if reduceTransparency {
                EnglobedTheme.Design.opaqueSurface
            } else {
                if performanceProfile.washBlur, !reduceMotion {
                    halo(offset: CGSize(width: -140, height: -180))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    halo(offset: CGSize(width: 160, height: 180))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.18),
                        EnglobedTheme.Design.background.opacity(0.94)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .animation(
            performanceProfile.washBlur
                ? EnglobedTheme.Design.animation(reduceMotion: reduceMotion, duration: EnglobedTheme.Design.fadeSlow)
                : nil,
            value: item.id
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func halo(offset: CGSize) -> some View {
        CachedImage(
            url: ArtURL.still(item, height: 256),
            targetSize: CGSize(width: 512, height: 512)
        ) { phase in
            if case .success(let image) = phase {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Color.clear
            }
        }
        .frame(width: 720, height: 720)
        .blur(radius: 105)
        .opacity(0.24)
        .offset(offset)
        .drawingGroup(opaque: true)
    }
}
