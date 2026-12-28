import EnglobeDCore
import StremioKit
import SwiftUI

struct PosterLink: View {
    @Environment(\.cardFocusedAction) private var cardFocused
    @Environment(\.cardChrome) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.performanceProfile) private var performance
    @Environment(\.openRoute) private var openRoute
    let item: Item
    var wide: Bool = false
    var previews = false
    var cardWidth: CGFloat? = nil
    var wideCardWidth: CGFloat? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 2
    @State private var opened = false
    @State private var focused = false

    static func columnCount(_ size: String) -> Int {
        switch size {
        case "large": return 4
        case "medium": return 5
        default: return 6
        }
    }

    static func width(_ size: String) -> CGFloat {
        switch size {
        case "large": return EnglobedTheme.Design.gridWidth4
        case "medium": return EnglobedTheme.Design.gridWidth5
        default: return EnglobedTheme.Design.gridWidth6
        }
    }

    private var stillWide: Bool { wide || item.isEpisode }
    private var posterSize: CGSize {
        let width = stillWide
            ? (wideCardWidth ?? cardWidth ?? EnglobedTheme.Design.gridWidth4)
            : (cardWidth ?? Self.width(chrome.posterSize))
        return stillWide
            ? CGSize(width: width, height: width * 9 / 16)
            : CGSize(width: width, height: width * 3 / 2)
    }

    private var fixedLayoutWidth: CGFloat? {
        let customWidth = stillWide ? (wideCardWidth ?? cardWidth) : cardWidth
        guard customWidth != nil else { return nil }
        return opened && !stillWide ? posterSize.height * 16 / 9 : posterSize.width
    }

    private var shape: MediaCard.Shape { opened || stillWide ? .video169 : .poster23 }

    private var relativeColumnCount: Int {
        if opened { return stillWide ? 4 : 3 }
        return stillWide ? 4 : Self.columnCount(chrome.posterSize)
    }

    private var previewable: Bool {
        previews
            && chrome.cardPreviews
            && performance.cardPreviews
            && (item.type == "Movie" || item.isSeries || item.isEpisode)
    }

    private var imageURL: URL? {
        stillWide
            ? ArtURL.still(item, height: Int(posterSize.height * 2))
            : ArtURL.poster(item, height: Int(posterSize.height * 2))
    }

    private var seriesInProgress: Bool {
        guard item.isSeries, item.userData?.played != true else { return false }
        if let left = item.userData?.unplayedItemCount, left > 0 { return true }
        if let pct = item.userData?.playedPercentage, pct > 0 { return true }
        return item.userData?.lastPlayedDate != nil
    }

    private var previewAnimation: Animation {
        reduceMotion
            ? .linear(duration: 0)
            : .easeOut(duration: EnglobedTheme.Design.fadeBase)
    }

    private var previewTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .leading)),
                removal: .opacity
            )
    }

    private var progress: Double? {
        guard let value = item.userData?.playedPercentage, value > 0, item.userData?.played != true else {
            return nil
        }
        return value / 100
    }

    var body: some View {
        let second = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init)
        let progressValue = progress
        MediaCard(
            title: item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""),
            subtitle: second ?? "",
            systemImage: stillWide ? "play.rectangle" : "photo",
            artworkURL: imageURL,
            shape: shape,
            width: fixedLayoutWidth,
            columnCount: relativeColumnCount,
            progress: opened ? nil : progressValue,
            progressAccessibilityLabel: progressValue.map { "\(Int(($0 * 100).rounded())) %" },
            topTrailingBadgeText: opened ? nil : unplayedCount,
            cornerSystemImage: opened ? nil : cornerImage,
            showsWatchedBadge: !opened && item.userData?.played == true,
            showsTitle: posterLines.contains("title"),
            showsSubtitle: posterLines.contains("year") && second != nil,
            titleLineLimit: titleLineLimit,
            subtitleLineLimit: subtitleLineLimit,
            textOpacity: opened ? 0.55 : 1,
            artworkOverlay: opened
                ? AnyView(CardPreview(item: item).transition(previewTransition))
                : nil,
            accessibilityLabelText: posterAccessibilityLabel,
            onFocusChange: { isFocused in
                focused = isFocused
                if isFocused {
                    cardFocused(item)
                } else {
                    withAnimation(previewAnimation) { opened = false }
                }
            },
            action: { openRoute(.item(item)) }
        )
        .itemMenu(item)
        .zIndex(opened ? 1 : 0)
        .animation(previewAnimation, value: opened)
        .task(id: focused) {
            guard focused, previewable else { return }
            try? await Task.sleep(for: CardPreviewTiming.rest)
            guard !Task.isCancelled, focused, PerformanceRuntime.profile.cardPreviews else { return }
            withAnimation(previewAnimation) { opened = true }
        }
    }

    private var unplayedCount: String? {
        guard !opened, item.isSeries, seriesInProgress,
              let left = item.userData?.unplayedItemCount, left > 0 else { return nil }
        return String(left)
    }

    private var cornerImage: String? {
        guard !opened, item.isSeries, seriesInProgress, unplayedCount == nil,
              item.userData?.played != true else { return nil }
        return "play.circle.fill"
    }

    private var posterLines: Set<String> {
        stillWide ? ["title", "year"] : chrome.posterLines
    }

    private var posterAccessibilityLabel: String {
        var parts: [String] = []
        if posterLines.contains("title") {
            parts.append(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
        }
        if posterLines.contains("year") {
            if item.isEpisode {
                parts.append(item.displayTitle)
            } else if let year = item.productionYear {
                parts.append(String(year))
            }
        }
        if let progress {
            parts.append("\(Int((progress * 100).rounded())) %")
        }
        let label = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        return label.isEmpty ? (item.name ?? item.displayTitle) : label
    }
}
