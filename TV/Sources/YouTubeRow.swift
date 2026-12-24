import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Unified YouTube row used across discovery lists, history, and collection pages.
/// Supports optional kind/origin label, duration, progress bar, and chevron.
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

    private static let thumbnailSize = CGSize(width: Theme.px(160), height: Theme.px(90))

    var body: some View {
        Button(action: open) {
            HStack(spacing: Theme.px(16)) {
                if let url = thumbnailURL.flatMap(URL.init(string:)) {
                    RemoteImage(url: url, targetSize: Self.thumbnailSize)
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .clipShape(.rect(cornerRadius: Theme.px(8)))
                } else {
                    Image(systemName: fallbackSystemImage)
                        .font(Theme.symbol(28))
                        .foregroundStyle(Theme.gray400)
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .background(Theme.gray800)
                        .clipShape(.rect(cornerRadius: Theme.px(8)))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Theme.px(6)) {
                    if let kindLabel {
                        Text(kindLabel)
                            .font(Theme.font(Theme.sm, .semibold))
                            .foregroundStyle(Theme.gray400)
                    }
                    Text(title)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(2)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                    if let progress {
                        ProgressView(value: progress)
                            .frame(maxWidth: Theme.px(320))
                    }
                }
                Spacer(minLength: Theme.px(12))
                if let trailingText {
                    Text(trailingText)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(Theme.gray400)
                        .monospacedDigit()
                }
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(Theme.symbol(16))
                        .foregroundStyle(Theme.gray400)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Theme.px(16))
            .frame(height: Theme.px(106))
        }
        .buttonStyle(RowStyle())
        .frame(maxWidth: .infinity)
        .accessibilityLabel(Text(accessibilityLabel))
        .focusedValue(\.youTubeItem, focusItem)
        .youTubeFocus(focus)
    }

    private func open() {
        guard !menuPresented else { return }
        onOpen()
    }
}

// MARK: - Adapters

extension YouTubeRow {
    /// Creates a row from a discovery item (collection pages, search results).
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
            showsChevron: true,
            fallbackSystemImage: fallback,
            focusItem: item.video.map { YouTubeItemBridge.item(for: $0) },
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: item.title
        )
    }

    /// Creates a row from a local history entry.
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
            showsChevron: true,
            fallbackSystemImage: "play.rectangle",
            focusItem: YouTubeLocalItemBridge.item(for: entry.metadata),
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: L("Open YouTube video %@", displayTitle)
        )
    }
}
