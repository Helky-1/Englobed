import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeHeroView: View {
    let item: YouTubeDiscoveryItem
    var focusNamespace: Namespace.ID? = nil
    let onOpen: () -> Void

    @Environment(\.youTubeItemMenuPresented) private var menuPresented

    var body: some View {
        HeroHeader(
            eyebrow: L("Featured on YouTube"),
            title: item.title,
            metadata: [item.subtitle, metadata].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
            summary: "",
            artworkURL: item.thumbnailURL.flatMap(URL.init(string:)),
            summaryLineLimit: 2,
            actions: {
                if item.video != nil {
                    PrimaryPlayButton(label: actionTitle, accessibilityLabel: actionTitle, action: open)
                        .youTubeDefaultFocus(true, namespace: focusNamespace)
                } else {
                    CircleGlassButton(
                        label: actionTitle,
                        systemImage: actionSystemImage,
                        action: open
                    )
                    .youTubeDefaultFocus(true, namespace: focusNamespace)
                }
            }
        )
        .focusedValue(\.youTubeItem, focusItem)
    }

    private var focusItem: Item? {
        item.video.map { YouTubeItemBridge.item(for: $0) }
    }

    private var actionTitle: String {
        item.video == nil ? L("Open") : L("Play")
    }

    private var actionSystemImage: String {
        item.video == nil ? "chevron.right" : "play.fill"
    }

    private func open() {
        guard !menuPresented else { return }
        onOpen()
    }

    private var metadata: String? {
        guard let video = item.video else { return nil }
        var parts: [String] = []
        if let duration = video.durationSeconds, duration > 0 {
            parts.append(PlayButtonInfoBuilder.clock(Double(duration) * 1_000))
        }
        if let views = video.viewCountText {
            parts.append(views)
        }
        if let published = video.publishedTimeText {
            parts.append(published)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
