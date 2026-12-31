import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeRoadmapDetailContent: View {
    let item: Item
    let videoID: YouTubeVideoID?
    let detailsPhase: YouTubeLoadPhase
    let metadata: String
    let description: String?
    let recommendations: [Item]
    let resumeMs: Double?
    let channelCollection: YouTubeDiscoveryCollection?
    let showsWatchLater: Bool
    let isInWatchLater: Bool
    let showsWatchLaterLimit: Bool
    let focusNamespace: Namespace.ID
    let onPlay: () -> Void
    let onRestart: () -> Void
    let onOpenChannel: (YouTubeDiscoveryCollection) -> Void
    let onToggleWatchLater: () -> Void
    let onRetry: () -> Void
    let onOpenRecommendation: (Item) -> Void

    private var durationMs: Double? {
        guard let ticks = item.runTimeTicks, ticks > 0 else { return nil }
        return Double(ticks) / 10_000
    }

    private var progress: Double? {
        guard let resumeMs, let durationMs, durationMs > 0 else { return nil }
        return min(1, max(0, resumeMs / durationMs))
    }

    private var remainingTime: String? {
        guard let resumeMs, let durationMs, durationMs > resumeMs else { return nil }
        let minutes = Int(ceil((durationMs - resumeMs) / 60_000))
        guard minutes > 0 else { return nil }
        return minutes >= 60
            ? L("%@h %@m", "\(minutes / 60)", "\(minutes % 60)")
            : L("%@m", "\(minutes)")
    }

    private var playLabel: String {
        resumeMs == nil ? L("Play") : L("Resume")
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                HeroHeader(
                    eyebrow: L("YouTube"),
                    title: item.displayTitle,
                    metadata: metadata,
                    summary: description ?? "",
                    artworkURL: ArtURL.backdrop(item) ?? ArtURL.poster(item),
                    summaryLineLimit: 3,
                    summaryIsLoading: detailsPhase == .loading && description == nil,
                    actions: { actionsContent }
                )
                if showsWatchLaterLimit, !isInWatchLater {
                    Text(L("Watch later is full; the oldest entry will be removed."))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 800, alignment: .leading)
                }
                if detailsPhase == .loading, description == nil {
                    EnglobedSkeletonView(style: .row)
                        .frame(maxWidth: 960, alignment: .leading)
                }
                if case .failed(let message) = detailsPhase {
                    YouTubeInlineErrorView(
                        message: message,
                        onRetry: onRetry
                    )
                    .frame(maxWidth: 960, alignment: .leading)
                }
                if let description, !description.isEmpty {
                    YouTubeDescriptionView(description: description)
                        .id(item.id)
                }
                if !recommendations.isEmpty {
                    recommendationsContent
                }
            }
            .youTubePagePadding()
        }
        .background(EnglobedDesign.background)
        .focusSection()
    }

    private var actionsContent: some View {
        HStack(spacing: 20) {
            PrimaryPlayButton(
                label: playLabel,
                accessibilityLabel: ["\(playLabel), \(item.displayTitle)", remainingTime]
                    .compactMap { $0 }
                    .joined(separator: ", "),
                progress: progress,
                remainingTime: remainingTime,
                isEnabled: videoID != nil,
                action: onPlay
            )
            .prefersDefaultFocus(true, in: focusNamespace)
            if resumeMs != nil {
                CircleGlassButton(
                    label: L("From the start"),
                    systemImage: "gobackward",
                    action: onRestart
                )
            }
            if let channelCollection {
                CircleGlassButton(
                    label: L("Open channel %@", channelCollection.title),
                    systemImage: "person.crop.circle",
                    action: { onOpenChannel(channelCollection) }
                )
            }
            if showsWatchLater {
                CircleGlassButton(
                    label: isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                    systemImage: isInWatchLater ? "bookmark.fill" : "bookmark",
                    isSelected: isInWatchLater,
                    action: onToggleWatchLater
                )
            }
        }
        .focusSection()
    }

    private var recommendationsContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            Text(L("Up next"))
                .font(EnglobedDesign.font(.headline, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
            ForEach(recommendations) { recommendation in
                YouTubeRow(item: recommendation) {
                    onOpenRecommendation(recommendation)
                }
            }
        }
        .frame(maxWidth: 960, alignment: .leading)
        .focusSection()
    }
}
