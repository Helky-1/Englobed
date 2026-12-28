import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeFollowButtonView: View {
    let channelID: YouTubeChannelID
    let title: String
    let thumbnailURL: String?

    @State private var localData = YouTubeLocalDataCenter.shared
    @Environment(\.youTubePresentationMode) private var presentation

    private var isAtLimit: Bool {
        !isFollowed && localData.subscriptions.count >= YouTubeLocalSubscriptionPolicy.limit
    }

    var body: some View {
        Group {
            if presentation == .roadmap {
                roadmapContent
            } else {
                legacyContent
            }
        }
        .task(id: channelID.rawValue) {
            await localData.load()
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            SectionPills(
                items: [
                    SectionPills.Item(
                        id: "follow",
                        title: isFollowed ? L("Unfollow") : L("Follow"),
                        isEnabled: !isAtLimit,
                        accessorySystemImage: isFollowed ? "checkmark" : "plus"
                    )
                ],
                selectedID: isFollowed ? "follow" : nil,
                onSelect: { _ in toggle() }
            )
            if isAtLimit {
                message(L("You can follow up to 500 channels on this Apple TV."))
            }
            if localData.lastOperationFailed {
                message(L("This local change couldn't be saved. Try again."))
            }
        }
        .focusSection()
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(EnglobedTheme.Design.font(.caption1))
            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 800, alignment: .leading)
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Button(action: toggle) {
                Label(isFollowed ? L("Unfollow") : L("Follow"), systemImage: isFollowed ? "checkmark" : "plus")
            }
            .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: isFollowed)))
            .disabled(isAtLimit)
            if isAtLimit {
                Text(L("You can follow up to 500 channels on this Apple TV."))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            }
            if localData.lastOperationFailed {
                Text(L("This local change couldn't be saved. Try again."))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            }
        }
        .focusSection()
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
