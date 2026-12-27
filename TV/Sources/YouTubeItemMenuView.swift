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

    private var watchLaterMetadata: YouTubeLocalVideoMetadata? {
        YouTubeLocalItemBridge.metadata(for: item)
    }

    private var isInWatchLater: Bool {
        guard let watchLaterMetadata else { return false }
        return localData.watchLater.contains { $0.videoID == watchLaterMetadata.videoID }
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
        if let removeWatchLater {
            removeWatchLater(watchLaterMetadata.videoID)
        } else {
            _ = localData.removeWatchLater(watchLaterMetadata.videoID)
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
