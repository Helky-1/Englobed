import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Unified YouTube video card used across discovery, local history, resume, and watch later.
/// Supports optional badge overlay, progress bar, and remove action.
struct YouTubeCard: View {
    let thumbnailURL: String?
    let title: String
    let subtitle: String?
    let badgeText: String?
    let badgeAlignment: Alignment
    let progress: Double?
    let focusItem: Item?
    var focus: YouTubeCardFocus? = nil
    let onOpen: () -> Void
    var onRemove: (() -> Void)? = nil
    let accessibilityLabel: String

    @Environment(\.youTubeItemMenuPresented) private var menuPresented

    static let size = CGSize(width: Theme.px(240), height: Theme.px(135))

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: Theme.px(8)) {
                    ZStack(alignment: badgeAlignment) {
                        RemoteImage(url: thumbnailURL.flatMap(URL.init(string:)), targetSize: Self.size)
                            .frame(width: Self.size.width, height: Self.size.height)
                        if let badgeText {
                            Text(badgeText)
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
                    Text(title)
                        .font(Theme.font(Theme.sm, .semibold))
                        .lineLimit(2)
                        .frame(width: Self.size.width, height: Theme.px(52), alignment: .topLeading)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                            .frame(width: Self.size.width, alignment: .leading)
                    }
                    if let progress {
                        ProgressView(value: progress)
                            .frame(width: Self.size.width)
                    }
                }
            }
            .buttonStyle(CardStyle())
            .frame(width: Self.size.width)
            .accessibilityLabel(Text(accessibilityLabel))
            .focusedValue(\.youTubeItem, focusItem)
            .youTubeFocus(focus)
            if let onRemove {
                Button(L("Remove from Watch later"), action: onRemove)
                    .buttonStyle(SoftPillStyle())
            }
        }
    }

    private func open() {
        guard !menuPresented else { return }
        onOpen()
    }
}

// MARK: - Adapters

extension YouTubeCard {
    /// Creates a card from a discovery item (search results, explore, shelves).
    init(
        item: YouTubeDiscoveryItem,
        focus: YouTubeCardFocus? = nil,
        onOpen: @escaping () -> Void
    ) {
        let badge: String?
        if let video = item.video {
            if video.isLive { badge = L("Live") }
            else if video.isShort { badge = L("Short") }
            else if let duration = video.durationSeconds, duration > 0 {
                badge = PlayButtonInfoBuilder.clock(Double(duration) * 1_000)
            } else { badge = nil }
        } else { badge = nil }

        let kind: String
        switch item {
        case .video: kind = L("Video")
        case .channel: kind = L("Channel")
        case .playlist: kind = L("Playlist")
        }

        self.init(
            thumbnailURL: item.thumbnailURL,
            title: item.title,
            subtitle: item.subtitle,
            badgeText: badge,
            badgeAlignment: .bottomTrailing,
            progress: nil,
            focusItem: item.video.map { YouTubeItemBridge.item(for: $0) },
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: L("%@: %@", kind, item.title)
        )
    }

    /// Creates a card from local video metadata (history, resume, watch later).
    init(
        metadata: YouTubeLocalVideoMetadata,
        progress: YouTubeProgress?,
        focus: YouTubeCardFocus? = nil,
        onOpen: @escaping () -> Void,
        onRemove: (() -> Void)? = nil
    ) {
        let progressValue: Double?
        if let progress,
           let resume = YouTubeProgressPolicy.resumeMs(for: progress),
           progress.durationMs > 0 {
            progressValue = min(max(resume / progress.durationMs, 0), 1)
        } else {
            progressValue = nil
        }

        self.init(
            thumbnailURL: metadata.thumbnailURL,
            title: metadata.title ?? metadata.videoID.rawValue,
            subtitle: metadata.channelName,
            badgeText: metadata.origin == .music ? L("YouTube Music") : L("YouTube"),
            badgeAlignment: .bottomLeading,
            progress: progressValue,
            focusItem: YouTubeLocalItemBridge.item(for: metadata),
            focus: focus,
            onOpen: onOpen,
            onRemove: onRemove,
            accessibilityLabel: L("Open YouTube video %@", metadata.title ?? metadata.videoID.rawValue)
        )
    }
}
