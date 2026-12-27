import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeSubscriptionsSectionView: View {
    @Bindable var store: YouTubeSubscriptionsFeedStore
    let subscriptions: [YouTubeLocalSubscription]
    let onOpen: (Item) -> Void
    let onOpenCollection: (YouTubeDiscoveryItem) -> Void
    var presentation: YouTubePresentationMode = .legacy
    var showsChannelCards = true
    var hasHiddenSubscriptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(
                presentation == .roadmap && !showsChannelCards
                    ? L("New from your channels")
                    : L("Subscriptions")
            )
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
            if subscriptions.isEmpty {
                YouTubeEmptyState(
                    systemImage: hasHiddenSubscriptions ? "eye.slash" : "person.crop.circle.badge.plus",
                    title: hasHiddenSubscriptions ? L("All subscriptions are hidden") : L("No subscriptions yet"),
                    message: hasHiddenSubscriptions
                        ? L("Unhide channels in Settings > Content filters.")
                        : L("Follow a channel to keep it here without a Google account.")
                )
            } else {
                if showsChannelCards {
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
                }
                YouTubeSubscriptionsRemoteView(
                    store: store,
                    onOpen: onOpen,
                    presentation: presentation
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
