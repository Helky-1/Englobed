import SwiftUI
import YouTubeMusicKit

struct YouTubeLocalSubscriptionCardView: View {
    let subscription: YouTubeLocalSubscription
    var presentation: YouTubePresentationMode = .legacy
    let onOpen: () -> Void

    var body: some View {
        if presentation == .roadmap {
            MediaCard(
                title: subscription.title,
                subtitle: L("Channel"),
                systemImage: "person.crop.circle",
                artworkURL: subscription.thumbnailURL.flatMap(URL.init(string:)),
                shape: .artistCircle,
                columnCount: 6,
                accessibilityLabelText: L("Open channel %@", subscription.title),
                action: onOpen
            )
        } else {
            legacyContent
        }
    }

    private var legacyContent: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                RemoteImage(
                    url: subscription.thumbnailURL.flatMap(URL.init(string:)),
                    targetSize: nil
                )
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.circle)
                Text(L("Channel"))
                    .font(EnglobedTheme.Design.font(.caption1, .medium))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(subscription.title)
                    .font(EnglobedTheme.Design.font(.body, .medium))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(MediaCardStyle())
        .accessibilityLabel(Text(L("Open channel %@", subscription.title)))
        .containerRelativeFrame(.horizontal, count: 6, spacing: EnglobedTheme.Design.space24) { width, _ in
            width
        }
    }
}
