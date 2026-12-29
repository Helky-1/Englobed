import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeCard: View {
    let thumbnailURL: String?
    let title: String
    let subtitle: String?
    let badgeText: String?
    let progress: Double?
    let focusItem: Item?
    var focus: YouTubeCardFocus? = nil
    let onOpen: () -> Void
    let accessibilityLabel: String
    var isLive: Bool = false

    @Environment(\.youTubeItemMenuPresented) private var menuPresented
    @State private var localData = YouTubeLocalDataCenter.shared

    static let size = CGSize(
        width: EnglobedDesign.gridWidth4,
        height: EnglobedDesign.gridWidth4 * 9 / 16
    )

    var body: some View {
        MediaCard(
            title: title,
            subtitle: subtitle ?? "",
            systemImage: "play.rectangle",
            artworkURL: thumbnailURL.flatMap(URL.init(string:)),
            shape: .video169,
            width: Self.size.width,
            progress: displayProgress,
            progressColor: EnglobedDesign.primaryText,
            progressAccessibilityLabel: displayProgress.map {
                String(format: "%.0f %%", $0 * 100)
            },
            badgeText: badgeText,
            isLive: isLive,
            accessibilityLabelText: accessibilityLabel,
            action: open
        )
        .focusedValue(\.youTubeItem, focusItem)
        .youTubeFocus(focus)
    }

    private var displayProgress: Double? {
        if let progress { return progress }
        guard let videoID = focusItem?.youtubeVideoID else { return nil }
        if let saved = localData.progress[videoID.rawValue] {
            return Self.ratio(for: saved)
        }
        let historical = localData.history.first { $0.videoID == videoID }?.progress
        return Self.ratio(for: historical)
    }

    private static func ratio(for progress: YouTubeProgress?) -> Double? {
        guard let progress,
              let resume = YouTubeProgressPolicy.resumeMs(for: progress),
              progress.durationMs > 0 else {
            return nil
        }
        return min(max(resume / progress.durationMs, 0), 1)
    }

    private func open() {
        guard !menuPresented else { return }
        onOpen()
    }
}

extension YouTubeCard {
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
        let subtitle: String?
        if let video = item.video {
            subtitle = Self.joinedMetadata([
                video.channelName,
                video.viewCountText,
                video.publishedTimeText,
            ])
        } else {
            subtitle = item.subtitle
        }
        let accessibility = item.video != nil
            ? L("Open YouTube video %@", item.title)
            : L("%@: %@", kind, item.title)

        self.init(
            thumbnailURL: item.thumbnailURL,
            title: item.title,
            subtitle: subtitle,
            badgeText: badge,
            progress: nil,
            focusItem: item.video.map { YouTubeItemBridge.item(for: $0) },
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: accessibility,
            isLive: item.video?.isLive == true
        )
    }

    init(
        metadata: YouTubeLocalVideoMetadata,
        progress: YouTubeProgress?,
        focus: YouTubeCardFocus? = nil,
        onOpen: @escaping () -> Void
    ) {
        let progressValue = Self.ratio(for: progress)
        let badge: String?
        if let duration = metadata.durationSeconds, duration > 0 {
            badge = PlayButtonInfoBuilder.clock(Double(duration) * 1_000)
        } else {
            badge = nil
        }

        self.init(
            thumbnailURL: metadata.thumbnailURL,
            title: metadata.title ?? metadata.videoID.rawValue,
            subtitle: metadata.channelName,
            badgeText: badge,
            progress: progressValue,
            focusItem: YouTubeLocalItemBridge.item(for: metadata),
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: L("Open YouTube video %@", metadata.title ?? metadata.videoID.rawValue)
        )
    }

    private static func joinedMetadata(_ parts: [String?]) -> String? {
        let values = parts.compactMap { part -> String? in
            guard let part else { return nil }
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }
}
