import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeLocalVideoRowView: View {
    let entry: YouTubeLocalHistoryEntry
    let onOpen: () -> Void

    private static let thumbnailSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Theme.px(16)) {
                RemoteImage(
                    url: entry.metadata.thumbnailURL.flatMap(URL.init(string:)),
                    targetSize: Self.thumbnailSize
                )
                .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                .clipShape(.rect(cornerRadius: Theme.px(8)))
                VStack(alignment: .leading, spacing: Theme.px(6)) {
                    Text(originTitle)
                        .font(Theme.font(Theme.xs, .semibold))
                        .foregroundStyle(Theme.gray400)
                    Text(displayTitle)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(2)
                    if let channel = entry.metadata.channelName, !channel.isEmpty {
                        Text(channel)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                    if let progressValue {
                        ProgressView(value: progressValue)
                            .frame(maxWidth: Theme.px(320))
                    }
                }
                Spacer(minLength: Theme.px(12))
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
        .accessibilityLabel(Text(L("Open YouTube video %@", displayTitle)))
    }

    private var displayTitle: String {
        entry.metadata.title ?? entry.videoID.rawValue
    }

    private var originTitle: String {
        entry.metadata.origin == .music ? L("YouTube Music") : L("YouTube")
    }

    private var progressValue: Double? {
        guard let progress = entry.progress,
              let resume = YouTubeProgressPolicy.resumeMs(for: progress),
              progress.durationMs > 0 else {
            return nil
        }
        return min(max(resume / progress.durationMs, 0), 1)
    }
}
