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

    private static let thumbnailSize = CGSize(width: 240, height: 135)

    var body: some View {
        Button(action: open) {
            HStack(spacing: MediaTheme.contentSpacing) {
                if let url = thumbnailURL.flatMap(URL.init(string:)) {
                    RemoteImage(url: url, targetSize: Self.thumbnailSize)
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .clipShape(.rect(cornerRadius: MediaTheme.badgeCornerRadius))
                } else {
                    Image(systemName: fallbackSystemImage)
                        .font(MediaTheme.mediaSymbol(48))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .background(MediaTheme.surfaceElevated)
                        .clipShape(.rect(cornerRadius: MediaTheme.badgeCornerRadius))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                    if let kindLabel {
                        Text(kindLabel)
                            .font(MediaTheme.font(.metadata, .semibold))
                            .foregroundStyle(MediaTheme.textTertiary)
                    }
                    Text(title)
                        .font(MediaTheme.font(.body, .medium))
                        .foregroundStyle(MediaTheme.textPrimary)
                        .lineLimit(2)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(MediaTheme.font(.metadata))
                            .foregroundStyle(MediaTheme.textTertiary)
                            .lineLimit(1)
                    }
                    PlaybackProgressBar(
                        progress: (progress ?? 0) * 100,
                        height: 4,
                        capsule: true
                    )
                    .opacity(progress == nil ? 0 : 1)
                    .accessibilityHidden(progress == nil)
                    .frame(maxWidth: 480, height: 4)
                }
                Spacer(minLength: MediaTheme.contentSpacing)
                if let trailingText {
                    Text(trailingText)
                        .font(MediaTheme.font(.metadata, .medium))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .monospacedDigit()
                }
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(MediaTheme.mediaSymbol(24))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, MediaTheme.controlHorizontalPadding)
            .frame(minHeight: 159)
        }
        .buttonStyle(MediaRowStyle())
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
            showsChevron: item.video == nil,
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
            showsChevron: false,
            fallbackSystemImage: "play.rectangle",
            focusItem: YouTubeLocalItemBridge.item(for: entry.metadata),
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: L("Open YouTube video %@", displayTitle)
        )
    }
}
