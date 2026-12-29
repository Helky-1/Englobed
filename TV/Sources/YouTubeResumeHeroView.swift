import EnglobeDCore
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeResumeHeroView: View {
    let entry: YouTubeLocalHistoryEntry
    let onOpen: (Item) -> Void
    let onInfo: (Item) -> Void
    let focusNamespace: Namespace.ID?

    @Environment(\.youTubeItemMenuPresented) private var menuPresented
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var showRemoveConfirmation = false

    private var item: Item {
        YouTubeLocalItemBridge.item(for: entry.metadata)
    }

    private var progress: Double? {
        guard let value = entry.progress,
              let resume = YouTubeProgressPolicy.resumeMs(for: value),
              value.durationMs > 0 else { return nil }
        return min(1, max(0, resume / value.durationMs))
    }

    private var remainingText: String? {
        guard let value = entry.progress,
              let resume = YouTubeProgressPolicy.resumeMs(for: value),
              value.durationMs > resume else { return nil }
        let minutes = Int(ceil(max(0, value.durationMs - resume) / 60_000))
        guard minutes > 0 else { return nil }
        return minutes >= 60
            ? L("%@h %@m", "\(minutes / 60)", "\(minutes % 60)")
            : L("%@m", "\(minutes)")
    }

    private var metadataText: String {
        var parts: [String] = []
        if let channel = entry.metadata.channelName, !channel.isEmpty {
            parts.append(channel)
        }
        if let duration = entry.metadata.durationSeconds, duration > 0 {
            parts.append(PlayButtonInfoBuilder.clock(Double(duration) * 1_000))
        }
        return parts.joined(separator: " · ")
    }

    private var isInWatchLater: Bool {
        localData.watchLater.contains { $0.videoID == entry.videoID }
    }

    var body: some View {
        HeroHeader(
            eyebrow: L("Resume"),
            title: entry.metadata.title ?? entry.videoID.rawValue,
            metadata: metadataText,
            summary: "",
            artworkURL: entry.metadata.thumbnailURL.flatMap(URL.init(string:)),
            summaryLineLimit: 2,
            actions: {
                PrimaryPlayButton(
                    label: L("Resume"),
                    accessibilityLabel: playAccessibilityLabel,
                    progress: progress,
                    remainingTime: remainingText,
                    onFocusChange: rememberFocus,
                    action: play
                )
                .youTubeDefaultFocus(true, namespace: focusNamespace)
                CircleGlassButton(
                    label: isInWatchLater ? L("Remove from Watch later") : L("Watch later"),
                    systemImage: isInWatchLater ? "bookmark.fill" : "bookmark",
                    isSelected: isInWatchLater,
                    onFocusChange: rememberFocus,
                    action: toggleWatchLater
                )
                CircleGlassButton(
                    label: L("View information"),
                    systemImage: "info.circle",
                    onFocusChange: rememberFocus,
                    action: { onInfo(item) }
                )
            }
        )
        .focusedValue(\.youTubeItem, item)
        .task(id: entry.id) {
            await localData.load()
        }
        .alert(L("Remove from Watch later?"), isPresented: $showRemoveConfirmation) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Remove"), role: .destructive, action: confirmRemoval)
        } message: {
            Text(L("This removes only the local entry on this Apple TV."))
        }
    }

    private var playAccessibilityLabel: String {
        var parts = [L("Resume"), entry.metadata.title ?? entry.videoID.rawValue]
        if let progress {
            parts.append(String(format: "%.0f %%", progress * 100))
        }
        if let remainingText {
            parts.append(remainingText)
        }
        return parts.joined(separator: ", ")
    }

    private func rememberFocus(_ focused: Bool) {
        guard focused else { return }
        YouTubeFocusCache.remember(entry.id, for: "home-resume")
    }

    private func play() {
        guard !menuPresented else { return }
        onOpen(item)
    }

    private func toggleWatchLater() {
        if isInWatchLater {
            showRemoveConfirmation = true
        } else {
            _ = localData.toggleWatchLater(metadata: entry.metadata)
        }
    }

    private func confirmRemoval() {
        _ = localData.removeWatchLater(entry.videoID)
    }
}
