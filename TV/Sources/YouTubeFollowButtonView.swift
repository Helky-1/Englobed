import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeFollowButtonView: View {
    let channelID: YouTubeChannelID
    let title: String
    let thumbnailURL: String?

    @State private var localData = YouTubeLocalDataCenter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: toggle) {
                Label(isFollowed ? L("Unfollow") : L("Follow"), systemImage: isFollowed ? "checkmark" : "plus")
            }
            .buttonStyle(SoftPillStyle(selected: isFollowed))
            .disabled(!isFollowed && localData.subscriptions.count >= YouTubeLocalSubscriptionPolicy.limit)
            if !isFollowed, localData.subscriptions.count >= YouTubeLocalSubscriptionPolicy.limit {
                Text(L("You can follow up to 500 channels on this Apple TV."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
            }
            if localData.lastOperationFailed {
                Text(L("This local change couldn't be saved. Try again."))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
            }
        }
        .focusSection()
        .task {
            await localData.load()
        }
    }

    private var isFollowed: Bool {
        localData.subscriptions.contains { $0.channelID == channelID }
    }

    private func toggle() {
        let subscription = YouTubeLocalSubscription(
            channelID: channelID,
            title: title,
            thumbnailURL: thumbnailURL,
            addedAt: Date.now.timeIntervalSince1970
        )
        _ = localData.toggle(subscription: subscription)
    }
}
