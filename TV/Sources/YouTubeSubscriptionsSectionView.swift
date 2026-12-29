import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeSubscriptionsSectionView: View {
    @Bindable var store: YouTubeSubscriptionsFeedStore
    let subscriptions: [YouTubeLocalSubscription]
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void
    var showsChannelCards = true
    var hasHiddenSubscriptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            if subscriptions.isEmpty {
                SectionHeader(L("Subscriptions"))
                YouTubeEmptyState(
                    systemImage: hasHiddenSubscriptions ? "eye.slash" : "person.crop.circle.badge.plus",
                    title: hasHiddenSubscriptions ? L("All subscriptions are hidden") : L("No subscriptions yet"),
                    message: hasHiddenSubscriptions
                        ? L("Unhide channels in Settings > Content filters.")
                        : L("Follow a channel to keep it here without a Google account.")
                )
            } else {
                if showsChannelCards {
                    SectionHeader(L("Subscriptions"))
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: EnglobedDesign.columnSpacing) {
                            ForEach(subscriptions) { subscription in
                                YouTubeLocalSubscriptionCardView(
                                    subscription: subscription
                                ) {
                                    onOpenCollection(collection(for: subscription))
                                }
                            }
                        }
                        .padding(.vertical, EnglobedDesign.space24)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .focusSection()
                }
                YouTubeSubscriptionsRemoteView(
                    store: store,
                    onOpen: onOpen
                )
            }
        }
        .focusSection()
    }

    private func collection(for subscription: YouTubeLocalSubscription) -> YouTubeDiscoveryItem {
        .channel(YouTubeDiscoveryCollection(
            id: subscription.channelID.rawValue,
            browseID: subscription.channelID.rawValue,
            title: subscription.title,
            thumbnailURL: subscription.thumbnailURL
        ))
    }
}
