import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeItemMenuView: View {
    let item: Item
    let play: (Item, Double?) -> Void
    let openChannel: (YouTubeDiscoveryItem) -> Void
    let showInfo: (Item) -> Void
    let cancel: () -> Void
    var presentation: YouTubePresentationMode = .legacy
    var removeWatchLater: ((YouTubeVideoID) -> Void)? = nil

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var details: YouTubeVideoDetails?
    @State private var showWatchLaterConfirmation = false
    @State private var isUpdatingFilters = false
    @State private var filterError = false
    @Namespace private var menuScope

    private var videoID: YouTubeVideoID? {
        item.youtubeVideoID
    }

    private var displayDetails: YouTubeVideoDetails? {
        guard let videoID, let details, details.videoID == videoID else { return nil }
        return details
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

    private var videoMetadata: YouTubeLocalVideoMetadata? {
        YouTubeLocalItemBridge.metadata(for: item)
    }

    private var isInWatchLater: Bool {
        guard let videoMetadata else { return false }
        return localData.watchLater.contains { $0.videoID == videoMetadata.videoID }
    }

    var body: some View {
        Group {
            if presentation == .roadmap {
                roadmapContent
            } else {
                legacyContent
            }
        }
        .task(id: item.id) {
            await localData.load()
            await loadDetails()
        }
        .alert(L("Remove from Watch later?"), isPresented: $showWatchLaterConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmWatchLaterRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private var roadmapContent: some View {
        OptionsPanel(title: item.displayTitle, onDismiss: cancel) {
            ScrollView {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                    ListRow(
                        title: isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                        systemImage: isInWatchLater ? "checkmark.circle" : "clock",
                        isSelected: isInWatchLater,
                        action: toggleWatchLater
                    )
                    .prefersDefaultFocus(true, in: menuScope)
                    ListRow(
                        title: L("Not interested"),
                        systemImage: "hand.raised",
                        isEnabled: videoMetadata != nil && !isUpdatingFilters,
                        action: hideVideo
                    )
                    if let channelCollection {
                        ListRow(
                            title: L("Hide channel %@", channelCollection.title),
                            systemImage: "eye.slash",
                            isEnabled: !isUpdatingFilters,
                            action: hideChannel
                        )
                    }
                    ListRow(
                        title: localData.contentFilters.hidesShorts ? L("Show Shorts") : L("Hide Shorts"),
                        systemImage: "rectangle.portrait",
                        isEnabled: !isUpdatingFilters,
                        action: toggleShorts
                    )
                    if filterError {
                        Text(L("Couldn't update content filters. Try again."))
                            .font(EnglobedTheme.Design.font(.caption1))
                            .foregroundStyle(EnglobedTheme.Design.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let channelCollection {
                        ListRow(
                            title: L("Open channel %@", channelCollection.title),
                            systemImage: "person.crop.circle",
                            showsChevron: true,
                            action: { openChannel(.channel(channelCollection)) }
                        )
                    }
                    ListRow(
                        title: L("From the start"),
                        systemImage: "gobackward",
                        isEnabled: videoID != nil,
                        action: restart
                    )
                    ListRow(
                        title: L("View information"),
                        systemImage: "info.circle",
                        showsChevron: true,
                        action: { showInfo(item) }
                    )
                    ListRow(
                        title: L("Cancel"),
                        systemImage: "xmark",
                        action: cancel
                    )
                }
            }
        }
        .background(Color.black.opacity(0.55))
        .ignoresSafeArea()
        .focusScope(menuScope)
    }

    private var legacyContent: some View {
        ZStack {
            EnglobedTheme.Design.background
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                    Text(item.displayTitle)
                        .font(EnglobedTheme.Design.font(.headline, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(3)
                        .padding(.bottom, EnglobedTheme.Design.space8)
                    Button(action: toggleWatchLater) {
                        Label(
                            isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                            systemImage: isInWatchLater ? "checkmark.circle" : "clock"
                        )
                    }
                    .buttonStyle(MediaMenuRowStyle(isSelected: isInWatchLater))
                    .prefersDefaultFocus(true, in: menuScope)
                    Button(L("Not interested"), action: hideVideo)
                        .buttonStyle(MediaMenuRowStyle())
                        .disabled(videoMetadata == nil || isUpdatingFilters)
                    if let channelCollection {
                        Button(L("Hide channel %@", channelCollection.title), action: hideChannel)
                            .buttonStyle(MediaMenuRowStyle())
                            .disabled(isUpdatingFilters)
                    }
                    Button(
                        localData.contentFilters.hidesShorts ? L("Show Shorts") : L("Hide Shorts"),
                        action: toggleShorts
                    )
                    .buttonStyle(MediaMenuRowStyle())
                    .disabled(isUpdatingFilters)
                    if filterError {
                        Text(L("Couldn't update content filters. Try again."))
                            .font(EnglobedTheme.Design.font(.caption1))
                            .foregroundStyle(EnglobedTheme.Design.error)
                    }
                    if let channelCollection {
                        Button(L("Open channel %@", channelCollection.title)) {
                            openChannel(.channel(channelCollection))
                        }
                        .buttonStyle(MediaMenuRowStyle())
                    }
                    Button(L("From the start"), action: restart)
                        .buttonStyle(MediaMenuRowStyle())
                        .disabled(videoID == nil)
                    Button(L("View information")) {
                        showInfo(item)
                    }
                    .buttonStyle(MediaMenuRowStyle())
                    Button(L("Cancel"), action: cancel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                }
            }
            .scrollClipDisabled()
            .frame(maxWidth: 720, maxHeight: 900)
            .padding(EnglobedTheme.Design.railSpacing)
            .background(
                EnglobedDesign.opaqueSurface,
                in: .rect(cornerRadius: EnglobedDesign.panelRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius, style: .continuous)
                    .stroke(EnglobedDesign.border, lineWidth: 1)
            }
            .focusScope(menuScope)
            .focusSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onExitCommand(perform: cancel)
    }

    private func hideVideo() {
        guard let videoMetadata else { return }
        updateFilters { localData.hideVideo(metadata: videoMetadata) }
    }

    private func hideChannel() {
        guard let channelCollection,
              let channelID = YouTubeChannelID(channelCollection.id)
                ?? YouTubeChannelID(channelCollection.browseID) else { return }
        let channel = YouTubeLocalSubscription(
            channelID: channelID,
            title: channelCollection.title,
            thumbnailURL: channelCollection.thumbnailURL,
            addedAt: Date().timeIntervalSince1970
        )
        updateFilters { localData.hideChannel(channel) }
    }

    private func toggleShorts() {
        let value = !localData.contentFilters.hidesShorts
        updateFilters { localData.setHidesShorts(value) }
    }

    private func updateFilters(_ write: @escaping () -> Task<Void, Never>) {
        guard !isUpdatingFilters else { return }
        isUpdatingFilters = true
        filterError = false
        Task {
            await write().value
            isUpdatingFilters = false
            if localData.lastOperationFailed {
                filterError = true
            } else {
                cancel()
            }
        }
    }

    private func toggleWatchLater() {
        guard let videoMetadata else { return }
        if isInWatchLater {
            showWatchLaterConfirmation = true
        } else {
            _ = localData.toggleWatchLater(metadata: videoMetadata)
        }
    }

    private func confirmWatchLaterRemoval() {
        guard let videoMetadata else { return }
        if let removeWatchLater {
            removeWatchLater(videoMetadata.videoID)
        } else {
            _ = localData.removeWatchLater(videoMetadata.videoID)
        }
    }

    private func restart() {
        guard let videoID else { return }
        YouTubeProgressStore.clear(videoID)
        play(item, 0)
    }

    private func loadDetails() async {
        guard let videoID else { return }
        do {
            let fetched = try await YouTubeDetails.fetch(videoID: videoID)
            guard !Task.isCancelled else { return }
            details = fetched
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            AppLog.warn("youtube", YouTubeDiagnosticsStore.redacted("menu details failed: \(error)"))
        }
    }
}
