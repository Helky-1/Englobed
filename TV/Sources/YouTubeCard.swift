import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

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
    let kindLabel: String?
    let presentation: YouTubePresentationMode
    var isLive: Bool = false

    @Environment(\.youTubeItemMenuPresented) private var menuPresented
    @State private var localData = YouTubeLocalDataCenter.shared

    static let size = EnglobedTheme.Design.videoCardSize
    static let roadmapSize = CGSize(
        width: EnglobedTheme.Design.gridWidth4,
        height: EnglobedTheme.Design.gridWidth4 * 9 / 16
    )

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        MediaCard(
            title: title,
            subtitle: subtitle ?? "",
            systemImage: "play.rectangle",
            artworkURL: thumbnailURL.flatMap(URL.init(string:)),
            shape: .video169,
            width: Self.roadmapSize.width,
            progress: displayProgress,
            progressColor: EnglobedTheme.Design.primaryText,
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

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    ZStack(alignment: .topLeading) {
                        RemoteImage(url: thumbnailURL.flatMap(URL.init(string:)), targetSize: nil)
                        if presentation == .legacy, let kindLabel, !kindLabel.isEmpty {
                            Text(kindLabel)
                                .font(EnglobedTheme.Design.font(.caption1, .medium))
                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.72), in: .rect(cornerRadius: EnglobedTheme.Design.badgeRadius))
                                .padding(EnglobedTheme.Design.space8)
                        }
                        if let badgeText {
                            Text(badgeText)
                                .font(EnglobedTheme.Design.font(.caption1, .medium))
                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.78), in: .rect(cornerRadius: EnglobedTheme.Design.badgeRadius))
                                .padding(EnglobedTheme.Design.space8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: badgeAlignment)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                    Text(title)
                        .font(EnglobedTheme.Design.font(.body, .medium))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    Text(subtitle ?? "")
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .lineLimit(presentation == .roadmap ? 2 : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PlaybackProgressBar(
                        progress: (displayProgress ?? 0) * 100,
                        height: 4,
                        capsule: true
                    )
                    .opacity(displayProgress == nil ? 0 : 1)
                    .accessibilityHidden(displayProgress == nil)
                    .frame(maxWidth: .infinity)
                    .frame(height: 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(MediaCardStyle())
            .accessibilityLabel(Text(accessibilityLabel))
            .focusedValue(\.youTubeItem, focusItem)
            .youTubeFocus(focus)
            if presentation == .legacy, let onRemove {
                Button(L("Remove from Watch later"), action: onRemove)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
        }
        .containerRelativeFrame(
            .horizontal,
            count: 4,
            spacing: YouTubeLayout.cardSpacing(for: presentation)
        )
    }

    private var displayProgress: Double? {
        if let progress { return progress }
        guard presentation == .roadmap, let videoID = focusItem?.youtubeVideoID else {
            return nil
        }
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
        presentation: YouTubePresentationMode = .legacy,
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
        if presentation == .roadmap, let video = item.video {
            subtitle = Self.joinedMetadata([
                video.channelName,
                video.viewCountText,
                video.publishedTimeText,
            ])
        } else {
            subtitle = item.subtitle
        }
        let accessibility: String
        if presentation == .roadmap, item.video != nil {
            accessibility = L("Open YouTube video %@", item.title)
        } else {
            accessibility = L("%@: %@", kind, item.title)
        }

        self.init(
            thumbnailURL: item.thumbnailURL,
            title: item.title,
            subtitle: subtitle,
            badgeText: badge,
            badgeAlignment: .bottomTrailing,
            progress: nil,
            focusItem: item.video.map { YouTubeItemBridge.item(for: $0) },
            focus: focus,
            onOpen: onOpen,
            accessibilityLabel: accessibility,
            kindLabel: kind,
            presentation: presentation,
            isLive: item.video?.isLive == true
        )
    }

    init(
        metadata: YouTubeLocalVideoMetadata,
        progress: YouTubeProgress?,
        focus: YouTubeCardFocus? = nil,
        presentation: YouTubePresentationMode = .legacy,
        onOpen: @escaping () -> Void,
        onRemove: (() -> Void)? = nil
    ) {
        let progressValue = Self.ratio(for: progress)
        let badge: String?
        if presentation == .roadmap {
            if let duration = metadata.durationSeconds, duration > 0 {
                badge = PlayButtonInfoBuilder.clock(Double(duration) * 1_000)
            } else {
                badge = nil
            }
        } else {
            badge = metadata.origin == .music ? L("YouTube Music") : L("YouTube")
        }
        let badgeAlignment: Alignment = presentation == .roadmap ? .bottomTrailing : .bottomLeading

        self.init(
            thumbnailURL: metadata.thumbnailURL,
            title: metadata.title ?? metadata.videoID.rawValue,
            subtitle: metadata.channelName,
            badgeText: badge,
            badgeAlignment: badgeAlignment,
            progress: progressValue,
            focusItem: YouTubeLocalItemBridge.item(for: metadata),
            focus: focus,
            onOpen: onOpen,
            onRemove: onRemove,
            accessibilityLabel: L("Open YouTube video %@", metadata.title ?? metadata.videoID.rawValue),
            kindLabel: nil,
            presentation: presentation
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
