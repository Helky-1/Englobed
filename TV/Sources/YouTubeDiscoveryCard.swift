import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryCard: View {
    let item: YouTubeDiscoveryItem
    let onOpen: () -> Void

    static let size = CGSize(width: Theme.px(240), height: Theme.px(135))

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                ZStack(alignment: .bottomTrailing) {
                    RemoteImage(url: item.thumbnailURL.flatMap(URL.init(string:)), targetSize: Self.size)
                        .frame(width: Self.size.width, height: Self.size.height)
                    if let badge {
                        Text(badge)
                            .font(Theme.font(Theme.xs, .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, Theme.px(8))
                            .padding(.vertical, Theme.px(3))
                            .background(.black.opacity(0.78), in: Capsule())
                            .padding(Theme.px(8))
                    }
                }
                .frame(width: Self.size.width, height: Self.size.height)
                .clipShape(.rect(cornerRadius: Theme.px(8)))
                Text(item.title)
                    .font(Theme.font(Theme.sm, .semibold))
                    .lineLimit(2)
                    .frame(width: Self.size.width, height: Theme.px(52), alignment: .topLeading)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .frame(width: Self.size.width, alignment: .leading)
                }
            }
        }
        .buttonStyle(CardStyle())
        .frame(width: Self.size.width)
        .accessibilityLabel(Text(L("%@: %@", kindLabel, item.title)))
    }

    private var badge: String? {
        guard let video = item.video else { return nil }
        if video.isLive { return L("Live") }
        if video.isShort { return L("Short") }
        guard let duration = video.durationSeconds, duration > 0 else { return nil }
        return PlayButtonInfoBuilder.clock(Double(duration) * 1_000)
    }

    private var kindLabel: String {
        switch item {
        case .video: return L("Video")
        case .channel: return L("Channel")
        case .playlist: return L("Playlist")
        }
    }
}
