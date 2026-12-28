import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeHeroView: View {
    let item: YouTubeDiscoveryItem
    var presentation: YouTubePresentationMode = .legacy
    var focusNamespace: Namespace.ID? = nil
    let onOpen: () -> Void

    @Environment(\.youTubeItemMenuPresented) private var menuPresented

    private static let aspectRatio: CGFloat = 1_000 / 300
    private static let maxHeight: CGFloat = 360
    private static let minHeight: CGFloat = 270

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        HeroHeader(
            eyebrow: L("Featured on YouTube"),
            title: item.title,
            metadata: [item.subtitle, metadata].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
            summary: "",
            artworkURL: item.thumbnailURL.flatMap(URL.init(string:)),
            summaryLineLimit: 2,
            actions: {
                if item.video != nil {
                    PrimaryPlayButton(accessibilityLabel: actionTitle, action: open)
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

    private var legacyContent: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = min(max(width / Self.aspectRatio, Self.minHeight), Self.maxHeight)
            let imageSize = CGSize(width: width, height: height)

            Button(action: open) {
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: item.thumbnailURL.flatMap(URL.init(string:)), targetSize: imageSize)
                        .frame(width: width, height: height)
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.88)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                        Text(L("Featured on YouTube"))
                            .font(EnglobedTheme.Design.font(.caption1, .medium))
                            .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        Text(item.title)
                            .font(EnglobedTheme.Design.font(.title1, .semibold))
                            .foregroundStyle(EnglobedTheme.Design.primaryText)
                            .lineLimit(2)
                        if let subtitle = item.subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(EnglobedTheme.Design.font(.body))
                                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                                .lineLimit(1)
                        }
                        if let metadata {
                            Text(metadata)
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                                .lineLimit(1)
                        }
                        Label(actionTitle, systemImage: actionSystemImage)
                            .font(EnglobedTheme.Design.font(.body, .semibold))
                            .foregroundStyle(EnglobedTheme.Design.primaryText)
                    }
                    .padding(EnglobedTheme.Design.railSpacing)
                    .frame(maxWidth: width * 0.60, alignment: .leading)
                }
                .frame(width: width, height: height)
                .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
            }
            .buttonStyle(MediaCardStyle(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
            .frame(width: width, height: height)
            .accessibilityLabel(Text(item.title))
            .focusedValue(\.youTubeItem, focusItem)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.maxHeight)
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
