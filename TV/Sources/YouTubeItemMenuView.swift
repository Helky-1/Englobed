import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeItemMenuView: View {
    let item: Item
    let play: (Item, Double?) -> Void
    let openChannel: (YouTubeDiscoveryItem) -> Void
    let showInfo: (Item) -> Void
    let cancel: () -> Void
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
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            Text(item.displayTitle)
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
                .lineLimit(3)
                .padding(.bottom, MediaTheme.compactSpacing)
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
                    .font(MediaTheme.font(.metadata))
                    .foregroundStyle(MediaTheme.error)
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
        .frame(maxWidth: 720, alignment: .leading)
        .padding(MediaTheme.railSpacing)
        .focusScope(menuScope)
        .focusSection()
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
