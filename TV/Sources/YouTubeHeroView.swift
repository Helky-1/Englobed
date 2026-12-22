import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeHeroView: View {
    let item: YouTubeDiscoveryItem
    let onOpen: () -> Void

    private static let size = CGSize(width: Theme.px(1_000), height: Theme.px(360))

    var body: some View {
        Button(action: onOpen) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: item.thumbnailURL.flatMap(URL.init(string:)), targetSize: Self.size)
                    .frame(width: Self.size.width, height: Self.size.height)
                LinearGradient(
                    colors: [.clear, .black.opacity(0.88)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: Theme.px(12)) {
                    Text(L("Featured on YouTube"))
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(Theme.gray300)
                    Text(item.title)
                        .font(Theme.font(Theme.xl3, .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                    }
                    if let metadata {
                        Text(metadata)
                            .font(Theme.font(Theme.sm, .medium))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                    }
                    Label(L("Open"), systemImage: "play.fill")
                        .font(Theme.font(Theme.base, .semibold))
                        .foregroundStyle(.white)
                        .padding(.top, Theme.px(4))
                }
                .padding(Theme.px(32))
                .frame(maxWidth: Theme.px(760), alignment: .leading)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .clipShape(.rect(cornerRadius: Theme.px(16)))
        }
        .buttonStyle(CardStyle(radius: Theme.px(16)))
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityLabel(Text(item.title))
    }

    private var metadata: String? {
        guard let video = item.video else { return nil }
        var parts: [String] = []
        if let duration = video.durationSeconds, duration > 0 {
            parts.append(PlayButtonInfoBuilder.clock(Double(duration) * 1_000))
        }
        if let views = video.viewCountText {
            parts.append(views)
        }
        if let published = video.publishedTimeText {
            parts.append(published)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
