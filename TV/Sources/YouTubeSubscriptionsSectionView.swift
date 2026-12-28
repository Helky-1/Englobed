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
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            if subscriptions.isEmpty {
                sectionTitle(L("Subscriptions"))
                YouTubeEmptyState(
                    systemImage: hasHiddenSubscriptions ? "eye.slash" : "person.crop.circle.badge.plus",
                    title: hasHiddenSubscriptions ? L("All subscriptions are hidden") : L("No subscriptions yet"),
                    message: hasHiddenSubscriptions
                        ? L("Unhide channels in Settings > Content filters.")
                        : L("Follow a channel to keep it here without a Google account."),
                    presentation: .roadmap
                )
            } else {
                if showsChannelCards {
                    sectionTitle(L("Subscriptions"))
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: EnglobedTheme.Design.columnSpacing) {
                            ForEach(subscriptions) { subscription in
                                YouTubeLocalSubscriptionCardView(
                                    subscription: subscription,
                                    presentation: .roadmap
                                ) {
                                    onOpenCollection(collection(for: subscription))
                                }
                            }
                        }
                        .padding(.vertical, EnglobedTheme.Design.space24)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .focusSection()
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

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(
                presentation == .roadmap && !showsChannelCards
                    ? L("New from your channels")
                    : L("Subscriptions")
            )
                .font(EnglobedTheme.Design.font(.headline, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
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
                        LazyHStack(alignment: .top, spacing: EnglobedTheme.Design.space24) {
                            ForEach(subscriptions) { subscription in
                                YouTubeLocalSubscriptionCardView(
                                    subscription: subscription,
                                    presentation: presentation
                                ) {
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

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(EnglobedTheme.Design.font(.headline, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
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
