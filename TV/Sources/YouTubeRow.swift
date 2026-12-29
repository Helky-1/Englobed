import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeRow: View {
    let thumbnailURL: String?
    let kindLabel: String?
    let title: String
    let subtitle: String?
    let trailingText: String?
    let progress: Double?
    let showsChevron: Bool
    let fallbackSystemImage: String
    let focusItem: Item?
    var focus: YouTubeCardFocus? = nil
    let onOpen: () -> Void
    let accessibilityLabel: String

    @Environment(\.youTubeItemMenuPresented) private var menuPresented

    static let thumbnailSize = CGSize(width: 240, height: 135)

    var body: some View {
        ListRow(
            title: title,
            subtitle: subtitle,
            metadata: trailingText,
            artworkURL: thumbnailURL.flatMap(URL.init(string:)),
            artworkSize: Self.thumbnailSize,
            artworkFallbackSystemImage: fallbackSystemImage,
            eyebrow: kindLabel,
            progress: progress,
            showsChevron: showsChevron,
            action: open
        )
        .accessibilityLabel(Text(accessibilityLabel))
        .focusedValue(\.youTubeItem, focusItem)
        .youTubeFocus(focus)
    }

    private func open() {
        guard !menuPresented else { return }
        onOpen()
    }
}

extension YouTubeRow {
    init(
        item: YouTubeDiscoveryItem,
        focus: YouTubeCardFocus? = nil,
        onOpen: @escaping () -> Void
    ) {
        let kind: String
        let fallback: String
        switch item {
        case .video:
            kind = L("Video")
            fallback = "play.rectangle"
        case .channel:
            kind = L("Channel")
            fallback = "person.crop.circle"
        case .playlist:
            kind = L("Playlist")
            fallback = "list.and.film"
        }

        let duration: String?
        if let video = item.video, let dur = video.durationSeconds, dur > 0 {
            duration = PlayButtonInfoBuilder.clock(Double(dur) * 1_000)
        } else {
            duration = nil
        }

        self.init(
            thumbnailURL: item.thumbnailURL,
            kindLabel: kind,
            title: item.title,
            subtitle: item.subtitle,
            trailingText: duration,
            progress: nil,
            showsChevron: item.video == nil,
            fallbackSystemImage: fallback,
            focusItem: item.video.map { YouTubeItemBridge.item(for: $0) },
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: item.title
        )
    }

    init(
        entry: YouTubeLocalHistoryEntry,
        focus: YouTubeCardFocus? = nil,
        onOpen: @escaping () -> Void
    ) {
        let progressValue: Double?
        if let progress = entry.progress,
           let resume = YouTubeProgressPolicy.resumeMs(for: progress),
           progress.durationMs > 0 {
            progressValue = min(max(resume / progress.durationMs, 0), 1)
        } else {
            progressValue = nil
        }

        let displayTitle = entry.metadata.title ?? entry.videoID.rawValue

        self.init(
            thumbnailURL: entry.metadata.thumbnailURL,
            kindLabel: entry.metadata.origin == .music ? L("YouTube Music") : L("YouTube"),
            title: displayTitle,
            subtitle: entry.metadata.channelName,
            trailingText: nil,
            progress: progressValue,
            showsChevron: false,
            fallbackSystemImage: "play.rectangle",
            focusItem: YouTubeLocalItemBridge.item(for: entry.metadata),
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: L("Open YouTube video %@", displayTitle)
        )
    }

    init(
        item: Item,
        focus: YouTubeCardFocus? = nil,
        onOpen: @escaping () -> Void
    ) {
        let duration: String?
        if let ticks = item.runTimeTicks, ticks > 0 {
            duration = PlayButtonInfoBuilder.clock(Double(ticks) / 10_000)
        } else {
            duration = nil
        }
        self.init(
            thumbnailURL: ArtURL.poster(item)?.absoluteString,
            kindLabel: L("Video"),
            title: item.displayTitle,
            subtitle: item.overview,
            trailingText: duration,
            progress: nil,
            showsChevron: false,
            fallbackSystemImage: "play.rectangle",
            focusItem: item,
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: L("Open YouTube video %@", item.displayTitle)
        )
    }
}
