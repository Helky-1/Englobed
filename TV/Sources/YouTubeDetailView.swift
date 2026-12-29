import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeDetailView: View {
    let item: Item

    @Environment(\.dismiss) private var dismiss
    @State private var choice: VersionChoice?
    @State private var resumeMs: Double?
    @State private var upNext: [Item] = []
    @State private var details: YouTubeVideoDetails?
    @State private var detailsPhase: YouTubeLoadPhase = .idle
    @State private var detailsReloadToken = 0
    @State private var selectedCollection: YouTubeDiscoveryItem?
    @State private var lastPlayAt: TimeInterval?
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var showWatchLaterConfirmation = false
    @Namespace private var detailScope

    private var videoID: YouTubeVideoID? {
        item.youtubeVideoID
    }

    private var displayDetails: YouTubeVideoDetails? {
        guard let videoID, let details, details.videoID == videoID else { return nil }
        return details
    }

    private var displayItem: Item {
        guard let details = displayDetails else { return item }
        var merged = item
        merged.name = details.title
        if let channelName = details.channelName { merged.overview = channelName }
        if let duration = details.durationSeconds, duration > 0 {
            merged.runTimeTicks = Int64(duration) * 10_000_000
        }
        if let thumbnail = details.thumbnailURL {
            var images = merged.imageTags ?? [:]
            images["primary"] = thumbnail
            merged.imageTags = images
            merged.backdropImageTags = [thumbnail]
        }
        return merged
    }

    private var visibleUpNext: [Item] {
        YouTubeContentFilterBridge.visible(upNext, filters: localData.contentFilters)
    }

    private var roadmapMetadataText: String {
        var parts: [String] = []
        if let channel = displayItem.overview, !channel.isEmpty { parts.append(channel) }
        if let details = displayDetails, let viewCount = details.viewCount {
            let formatted = viewCount.formatted(.number.grouping(.automatic).locale(AppLanguage.locale))
            parts.append(L("%@ views", formatted))
        }
        if let publishedAt = displayDetails?.publishedAt {
            parts.append(publishedAt.formatted(
                .dateTime.year().month(.wide).day().locale(AppLanguage.locale)
            ))
        }
        if let duration = durationText(for: displayItem) { parts.append(duration) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        YouTubeRoadmapDetailContent(
            item: displayItem,
            videoID: videoID,
            detailsPhase: detailsPhase,
            metadata: roadmapMetadataText,
            description: displayDetails?.description,
            recommendations: visibleUpNext,
            resumeMs: resumeMs,
            channelCollection: channelCollection,
            showsWatchLater: watchLaterMetadata != nil,
            isInWatchLater: isInWatchLater,
            showsWatchLaterLimit: localData.watchLater.count >= YouTubeLocalWatchLaterPolicy.limit,
            focusNamespace: detailScope,
            onPlay: { open(startMs: resumeMs) },
            onRestart: restart,
            onOpenChannel: { selectedCollection = .channel($0) },
            onToggleWatchLater: toggleWatchLater,
            onRetry: retryDetails,
            onOpenRecommendation: { open($0, startMs: nil, rememberRecent: false) }
        )
        .focusScope(detailScope)
        .task(id: item.id) {
            await localData.load()
            reloadProgress()
        }
        .task(id: "\(item.id)-details-\(detailsReloadToken)") {
            await loadDetails()
        }
        .task(id: item.id) {
            upNext = []
            guard let videoID else { return }
            let recommendations = await YouTubeUpNext.fetch(videoID: videoID)
            guard !Task.isCancelled else { return }
            upNext = recommendations
        }
        .fullScreenCover(item: $selectedCollection) { collection in
            YouTubeCollectionView(item: collection)
        }
        .playFlow($choice) {
            reloadProgress()
        }
        .onExitCommand {
            dismiss()
        }
        .alert(L("Remove from Watch later?"), isPresented: $showWatchLaterConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmWatchLaterRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private func durationText(for item: Item) -> String? {
        guard let ticks = item.runTimeTicks, ticks > 0 else { return nil }
        return PlayButtonInfoBuilder.clock(Double(ticks) / 10_000)
    }

    private var channelCollection: YouTubeDiscoveryCollection? {
        guard let rawID = displayDetails?.channelID ?? item.channelId,
              YouTubeChannelID(rawID) != nil else { return nil }
        return YouTubeDiscoveryCollection(
            id: rawID,
            browseID: rawID,
            title: displayDetails?.channelName ?? item.channelName ?? L("YouTube channel"),
            subtitle: nil,
            thumbnailURL: nil
        )
    }

    private var watchLaterMetadata: YouTubeLocalVideoMetadata? {
        YouTubeLocalItemBridge.metadata(for: displayItem)
    }

    private var isInWatchLater: Bool {
        guard let watchLaterMetadata else { return false }
        return localData.watchLater.contains { $0.videoID == watchLaterMetadata.videoID }
    }

    private func toggleWatchLater() {
        guard let watchLaterMetadata else { return }
        if isInWatchLater {
            showWatchLaterConfirmation = true
        } else {
            _ = localData.toggleWatchLater(metadata: watchLaterMetadata)
        }
    }

    private func confirmWatchLaterRemoval() {
        guard let watchLaterMetadata else { return }
        _ = localData.removeWatchLater(watchLaterMetadata.videoID)
    }

    private func loadDetails() async {
        detailsPhase = .loading
        guard let videoID else {
            detailsPhase = .loaded
            return
        }
        do {
            let fetched = try await YouTubeDetails.fetch(videoID: videoID)
            guard !Task.isCancelled else { return }
            details = fetched
            detailsPhase = .loaded
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled else { return }
            detailsPhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
            AppLog.warn("youtube", "details failed")
        }
    }

    private func retryDetails() {
        detailsReloadToken &+= 1
    }

    private func reloadProgress() {
        resumeMs = videoID.flatMap { YouTubeProgressStore.resumeMs(for: $0) }
    }

    private func restart() {
        guard let videoID else { return }
        YouTubeProgressStore.clear(videoID)
        resumeMs = nil
        open(startMs: 0)
    }

    private func open(
        _ selected: Item? = nil,
        startMs: Double?,
        rememberRecent: Bool = true
    ) {
        let selectedItem = selected ?? displayItem
        guard selectedItem.youtubeVideoID != nil else { return }
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: now)
        guard gate.accepted else { return }
        lastPlayAt = gate.nextStamp
        var version = VersionChoice(item: selectedItem, startMs: startMs, mode: .straight)
        version.rememberYouTubeRecent = rememberRecent
        version.recordYouTubeHistory = true
        choice = version
    }
}
