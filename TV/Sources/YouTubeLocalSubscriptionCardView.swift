import SwiftUI
import YouTubeMusicKit

struct YouTubeLocalSubscriptionCardView: View {
    let subscription: YouTubeLocalSubscription
    var presentation: YouTubePresentationMode = .legacy
    let onOpen: () -> Void

    private static let size = CGSize(
        width: MediaTheme.collectionArtworkSize,
        height: MediaTheme.collectionArtworkSize
    )

    var body: some View {
        if presentation == .roadmap {
            MediaCard(
                title: subscription.title,
                subtitle: L("Channel"),
                systemImage: "person.crop.circle",
                artworkURL: subscription.thumbnailURL.flatMap(URL.init(string:)),
                shape: .artistCircle,
                width: EnglobedTheme.Design.gridWidth6,
                accessibilityLabelText: L("Open channel %@", subscription.title),
                action: onOpen
            )
        } else {
            legacyContent
        }
    }

    private var legacyContent: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                RemoteImage(
                    url: subscription.thumbnailURL.flatMap(URL.init(string:)),
                    targetSize: Self.size
                )
                .frame(width: Self.size.width, height: Self.size.height)
                .clipShape(.circle)
                Text(L("Channel"))
                    .font(MediaTheme.font(.metadata, .medium))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .frame(height: 30, alignment: .leading)
                Text(subscription.title)
                    .font(MediaTheme.font(.body, .medium))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .lineLimit(2)
                    .frame(width: Self.size.width, height: 72, alignment: .topLeading)
            }
        }
        .buttonStyle(MediaCardStyle())
        .frame(width: Self.size.width)
        .accessibilityLabel(Text(L("Open channel %@", subscription.title)))
    }
}
