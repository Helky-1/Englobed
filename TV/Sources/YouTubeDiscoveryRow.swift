import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryRow: View {
    let item: YouTubeDiscoveryItem
    let onOpen: () -> Void

    private static let thumbnailSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Theme.px(16)) {
                if let url = item.thumbnailURL.flatMap(URL.init(string:)) {
                    RemoteImage(url: url, targetSize: Self.thumbnailSize)
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .clipShape(.rect(cornerRadius: Theme.px(8)))
                } else {
                    Image(systemName: systemImage)
                        .font(Theme.symbol(28))
                        .foregroundStyle(Theme.gray400)
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .background(Theme.gray800)
                        .clipShape(.rect(cornerRadius: Theme.px(8)))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Theme.px(6)) {
                    Text(kindLabel)
                        .font(Theme.font(Theme.xs, .semibold))
                        .foregroundStyle(Theme.gray400)
                    Text(item.title)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(2)
                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Theme.px(12))
                if let duration = item.video?.durationSeconds, duration > 0 {
                    Text(PlayButtonInfoBuilder.clock(Double(duration) * 1_000))
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(Theme.gray400)
                        .monospacedDigit()
                }
                Image(systemName: "chevron.right")
                    .font(Theme.symbol(16))
                    .foregroundStyle(Theme.gray400)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.px(16))
            .frame(height: Theme.px(106))
        }
        .buttonStyle(RowStyle())
        .frame(maxWidth: .infinity)
        .accessibilityLabel(Text(item.title))
    }

    private var systemImage: String {
        switch item {
        case .video: return "play.rectangle"
        case .channel: return "person.crop.circle"
        case .playlist: return "list.and.film"
        }
    }

    private var kindLabel: String {
        switch item {
        case .video: return L("Video")
        case .channel: return L("Channel")
        case .playlist: return L("Playlist")
        }
    }
}
