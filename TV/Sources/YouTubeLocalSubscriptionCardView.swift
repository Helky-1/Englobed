import SwiftUI
import YouTubeMusicKit

struct YouTubeLocalSubscriptionCardView: View {
    let subscription: YouTubeLocalSubscription
    let onOpen: () -> Void

    private static let size = CGSize(width: Theme.px(180), height: Theme.px(180))

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: Theme.px(12)) {
                RemoteImage(
                    url: subscription.thumbnailURL.flatMap(URL.init(string:)),
                    targetSize: Self.size
                )
                .frame(width: Self.size.width, height: Self.size.height)
                .clipShape(.circle)
                Text(subscription.title)
                    .font(Theme.font(Theme.base, .semibold))
                    .lineLimit(2)
                    .frame(width: Self.size.width)
            }
        }
        .buttonStyle(CardStyle())
        .frame(width: Self.size.width)
        .accessibilityLabel(Text(L("Open channel %@", subscription.title)))
    }
}
