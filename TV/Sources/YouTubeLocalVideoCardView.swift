import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeLocalVideoCardView: View {
    let metadata: YouTubeLocalVideoMetadata
    let progress: YouTubeProgress?
    let onOpen: () -> Void
    var onRemove: (() -> Void)? = nil

    static let size = CGSize(width: Theme.px(240), height: Theme.px(135))

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: Theme.px(8)) {
                    ZStack(alignment: .bottomLeading) {
                        RemoteImage(
                            url: metadata.thumbnailURL.flatMap(URL.init(string:)),
                            targetSize: Self.size
                        )
                        .frame(width: Self.size.width, height: Self.size.height)
                        Text(originTitle)
                            .font(Theme.font(Theme.xs, .semibold))
                            .padding(.horizontal, Theme.px(8))
                            .padding(.vertical, Theme.px(3))
                            .background(.black.opacity(0.78), in: Capsule())
                            .padding(Theme.px(8))
                    }
                    .frame(width: Self.size.width, height: Self.size.height)
                    .clipShape(.rect(cornerRadius: Theme.px(8)))
                    Text(displayTitle)
                        .font(Theme.font(Theme.sm, .semibold))
                        .lineLimit(2)
                        .frame(width: Self.size.width, height: Theme.px(52), alignment: .topLeading)
                    if let channel = metadata.channelName, !channel.isEmpty {
                        Text(channel)
                            .font(Theme.font(Theme.xs))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                            .frame(width: Self.size.width, alignment: .leading)
                    }
                    if let progressValue {
                        ProgressView(value: progressValue)
                            .frame(width: Self.size.width)
                    }
                }
            }
            .buttonStyle(CardStyle())
            .frame(width: Self.size.width)
            .accessibilityLabel(Text(L("Open YouTube video %@", displayTitle)))
            if let onRemove {
                Button(L("Remove from Watch later"), action: onRemove)
                    .buttonStyle(SoftPillStyle())
            }
        }
    }

    private var displayTitle: String {
        metadata.title ?? metadata.videoID.rawValue
    }

    private var originTitle: String {
        metadata.origin == .music ? L("YouTube Music") : L("YouTube")
    }

    private var progressValue: Double? {
        guard let progress,
              let resume = YouTubeProgressPolicy.resumeMs(for: progress),
              progress.durationMs > 0 else {
            return nil
        }
        return min(max(resume / progress.durationMs, 0), 1)
    }
}
