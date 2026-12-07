import SwiftUI

/// The title's backdrop over the top 85% of the screen, under the rail, shaded into the page.
struct ItemBackdrop: View {
    @Environment(Session.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: Item
    /// Over the background from artwork: the art fades out into it, rather than into the page's
    /// colour, which would cover the blurred art beneath (as the web app's `data-art-wash` does).
    var overArtwork = false

    private static var height: CGFloat { Theme.px(612) + Theme.topBarInset }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width + Theme.railInset, Self.height * 2.6)
            ZStack(alignment: .bottom) {
                RemoteImage(url: ArtURL.backdrop(item, height: 1080))
                    .frame(width: width, height: Self.height)
                    .id(item.id)
                    .transition(.opacity)
                    .mask(
                        LinearGradient(
                            stops: [.init(color: .clear, location: 0), .init(color: .black, location: Theme.px(192) / width)],
                            startPoint: .start,
                            endPoint: .end
                        )
                    )
                    // Over the artwork, it fades out downwards and towards the details too.
                    .mask(
                        LinearGradient(
                            stops: overArtwork
                                ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)]
                                : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .mask(
                        LinearGradient(
                            stops: overArtwork
                                ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)]
                                : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                            startPoint: .start,
                            endPoint: .end
                        )
                    )
                    .frame(maxWidth: .infinity, alignment: .trailing)
                if !overArtwork {
                LinearGradient(
                    stops: [
                        .init(color: Theme.background, location: 0),
                        .init(color: Theme.background.opacity(0.6), location: 0.4),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .start,
                    endPoint: .end
                )
                LinearGradient(
                    stops: [
                        .init(color: Theme.background, location: 0),
                        .init(color: Theme.background.opacity(0.7), location: 0.5),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .bottom,
                    endPoint: .top
                )
                .frame(height: Self.height * 3 / 4)
                }
            }
            .frame(height: Self.height)
        }
        .frame(height: Self.height)
        .padding(.leading, -Theme.railInset)
        // Up under the top bar too, where there is one.
        .padding(.top, -Theme.topBarInset)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(Motion.heroCrossfade(reduceMotion: reduceMotion), value: item.id)
    }
}
