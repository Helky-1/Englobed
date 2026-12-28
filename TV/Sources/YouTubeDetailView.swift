import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeDetailView: View {
    let item: Item

    @Environment(\.dismiss) private var dismiss
    @Environment(\.youTubePresentationMode) private var presentation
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
    @FocusState private var playFocused: Bool
    @Namespace private var detailScope

    private static let thumbnailSize = CGSize(width: 720, height: 405)
    private static let recommendationThumbnailSize = CGSize(width: 192, height: 108)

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

    private var metadataText: String? {
        var parts: [String] = []
        if let duration = durationText(for: displayItem) { parts.append(duration) }
        if let details = displayDetails, let viewCount = details.viewCount {
            let formatted = viewCount.formatted(.number.grouping(.automatic).locale(AppLanguage.locale))
            parts.append(L("%@ views", formatted))
        }
        if let publishedAt = displayDetails?.publishedAt {
            parts.append(publishedAt.formatted(
                .dateTime.year().month(.wide).day().locale(AppLanguage.locale)
            ))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
        Group {
            if presentation == .roadmap {
                roadmapContent
            } else {
                legacyContent
            }
        }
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

    private var roadmapContent: some View {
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
    }

    private var legacyContent: some View {
        ZStack(alignment: .topLeading) {
            ItemBackdrop(item: displayItem)
            ScrollView {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.sectionSpacing) {
                    Button {
                        dismiss()
                    } label: {
                        Label(L("Back"), systemImage: "arrow.left")
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))

                    HStack(alignment: .bottom, spacing: EnglobedTheme.Design.sectionSpacing) {
                        RemoteImage(url: ArtURL.poster(displayItem), targetSize: Self.thumbnailSize)
                            .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                            .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                            .overlay {
                                RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius)
                                    .stroke(EnglobedTheme.Design.border, lineWidth: 1)
                            }
                            .shadow(color: .black.opacity(0.6), radius: 36, y: 18)

                        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                            Text(L("YouTube"))
                                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                            Text(displayItem.name ?? videoID?.rawValue ?? "")
                                .font(EnglobedTheme.Design.font(.title2, .semibold))
                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                .lineLimit(3)
                            if let overview = displayItem.overview, !overview.isEmpty {
                                Text(overview)
                                    .font(EnglobedTheme.Design.font(.body))
                                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                                    .lineLimit(3)
                            }
                            if let metadata = metadataText {
                                Text(metadata)
                                    .font(EnglobedTheme.Design.font(.caption1, .medium))
                                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                    .monospacedDigit()
                            }
                            actions
                            if !isInWatchLater, localData.watchLater.count >= YouTubeLocalWatchLaterPolicy.limit {
                                Text(L("Watch later is full; the oldest entry will be removed."))
                                    .font(EnglobedTheme.Design.font(.caption1))
                                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                            }
                        }
                        .frame(maxWidth: 960, alignment: .leading)
                    }

                    if detailsPhase == .loading, displayDetails == nil {
                        MediaLoadingView(kind: .videoRow)
                            .frame(maxWidth: 960, alignment: .leading)
                    }
                    if case .failed(let message) = detailsPhase {
                        YouTubeInlineErrorView(message: message, onRetry: retryDetails)
                            .frame(maxWidth: 960, alignment: .leading)
                    }
                    if let description = displayDetails?.description, !description.isEmpty {
                        YouTubeDescriptionView(description: description)
                            .id(item.id)
                    }

                    if !visibleUpNext.isEmpty {
                        upNextSection
                    }
                }
                .youTubePagePadding()
            }
            .mediaEdgeToEdge()
        }
        .washed(by: displayItem)
    }

    private var upNextSection: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(L("Up next"))
                .font(EnglobedTheme.Design.font(.headline, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            ForEach(visibleUpNext) { recommendation in
                Button {
                    open(recommendation, startMs: nil, rememberRecent: false)
                } label: {
                    HStack(spacing: EnglobedTheme.Design.space16) {
                        RemoteImage(
                            url: ArtURL.poster(recommendation),
                            targetSize: Self.recommendationThumbnailSize
                        )
                        .frame(
                            width: Self.recommendationThumbnailSize.width,
                            height: Self.recommendationThumbnailSize.height
                        )
                        .clipShape(.rect(cornerRadius: EnglobedTheme.Design.badgeRadius))
                        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                            Text(recommendation.displayTitle)
                                .font(EnglobedTheme.Design.font(.body, .medium))
                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                .lineLimit(2)
                            if let channel = recommendation.overview, !channel.isEmpty {
                                Text(channel)
                                    .font(EnglobedTheme.Design.font(.caption1))
                                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: EnglobedTheme.Design.space16)
                        if let duration = durationText(for: recommendation) {
                            Text(duration)
                                .font(EnglobedTheme.Design.font(.caption1, .medium))
                                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                                .monospacedDigit()
                        }
                        Image(systemName: "play.fill")
                            .font(EnglobedTheme.Design.icon(24))
                            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, 12)
                    .frame(minHeight: 144)
                }
                .buttonStyle(MediaRowStyle())
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(L("Open YouTube video %@", recommendation.displayTitle)))
            }
        }
        .frame(maxWidth: 960, alignment: .leading)
        .focusSection()
    }

    private func durationText(for item: Item) -> String? {
        guard let ticks = item.runTimeTicks, ticks > 0 else { return nil }
        return PlayButtonInfoBuilder.clock(Double(ticks) / 10_000)
    }

    private var actions: some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            Button {
                open(startMs: resumeMs)
            } label: {
                Label(resumeMs == nil ? L("Play") : L("Resume"), systemImage: "play.fill")
            }
            .buttonStyle(MediaButtonStyle(kind: .primary))
            .disabled(videoID == nil)
            .focused($playFocused)
            .defaultFocus($playFocused, true)
            .prefersDefaultFocus(true, in: detailScope)

            if resumeMs != nil {
                Button(L("From the start")) {
                    restart()
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
            if let channelCollection {
                Button(L("Open channel %@", channelCollection.title)) {
                    selectedCollection = .channel(channelCollection)
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
            if let watchLaterMetadata {
                Button(action: toggleWatchLater) {
                    Label(
                        isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                        systemImage: isInWatchLater ? "checkmark.circle" : "clock"
                    )
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: isInWatchLater)))
            }
        }
        .focusSection()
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
