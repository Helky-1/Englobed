import SwiftUI
import YouTubeMusicKit

struct YouTubeLocalSubscriptionCardView: View {
    let subscription: YouTubeLocalSubscription
    let onOpen: () -> Void

    var body: some View {
        MediaCard(
            title: subscription.title,
            subtitle: L("Channel"),
            systemImage: "person.crop.circle",
            artworkURL: subscription.thumbnailURL.flatMap(URL.init(string:)),
            shape: .artistCircle,
            width: EnglobedDesign.gridWidth6,
            accessibilityLabelText: L("Open channel %@", subscription.title),
            action: onOpen
        )
    }
}
