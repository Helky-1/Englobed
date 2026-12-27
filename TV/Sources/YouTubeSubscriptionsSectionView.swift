import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeSubscriptionsSectionView: View {
    @Bindable var store: YouTubeSubscriptionsFeedStore
    let subscriptions: [YouTubeLocalSubscription]
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(L("Subscriptions"))
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
            if subscriptions.isEmpty {
                YouTubeEmptyState(
                    systemImage: "person.crop.circle.badge.plus",
                    title: L("No subscriptions yet"),
                    message: L("Follow a channel to keep it here without a Google account.")
                )
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: MediaTheme.cardSpacing) {
                        ForEach(subscriptions) { subscription in
                            YouTubeLocalSubscriptionCardView(subscription: subscription) {
                                onOpenCollection(collection(for: subscription))
                            }
                        }
                    }
                    .padding(.vertical, MediaTheme.focusReserve)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                YouTubeSubscriptionsRemoteView(store: store, onOpen: onOpen)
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
