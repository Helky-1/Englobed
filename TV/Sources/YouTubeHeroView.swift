import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeHeroView: View {
    let item: YouTubeDiscoveryItem
    let onOpen: () -> Void

    @Environment(\.youTubeItemMenuPresented) private var menuPresented

    private static let aspectRatio: CGFloat = 1_000 / 360
    private static let maxHeight: CGFloat = Theme.px(360)
    private static let minHeight: CGFloat = Theme.px(240)

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = min(max(width / Self.aspectRatio, Self.minHeight), Self.maxHeight)
            let imageSize = CGSize(width: width, height: height)

            Button(action: open) {
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: item.thumbnailURL.flatMap(URL.init(string:)), targetSize: imageSize)
                        .frame(width: width, height: height)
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
                    .frame(maxWidth: width * 0.76, alignment: .leading)
                }
                .frame(width: width, height: height)
                .clipShape(.rect(cornerRadius: Theme.px(16)))
            }
            .buttonStyle(CardStyle(radius: Theme.px(16)))
            .frame(width: width, height: height)
            .accessibilityLabel(Text(item.title))
            .focusedValue(\.youTubeItem, focusItem)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.maxHeight)
    }

    private var focusItem: Item? {
        item.video.map { YouTubeItemBridge.item(for: $0) }
    }

    private func open() {
        guard !menuPresented else { return }
        onOpen()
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
