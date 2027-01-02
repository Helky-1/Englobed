import EnglobeDCore
import StremioKit
import SwiftUI

struct WideRow<Action: View>: View {
    let title: String
    let items: [Item]
    var upcoming = false
    var seriesArtwork = false
    var rowId: String? = nil
    var cardWidth: CGFloat? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 2
    var titleSpacing: CGFloat = EnglobedDesign.space24
    var verticalPadding: CGFloat = EnglobedDesign.space24
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action
    @Namespace private var rowScope
    @State private var restoredId: String?

    var body: some View {
        let indexById = itemIndexById
        Shelf(
            title: title,
            isEmpty: items.isEmpty,
            emptyMessage: L("Nothing here yet."),
            accessory: AnyView(action()),
            titleSpacing: titleSpacing,
            verticalPadding: verticalPadding
        ) {
            ForEach(items) { item in
                WideCard(
                    item: item,
                    upcoming: upcoming,
                    seriesArtwork: seriesArtwork,
                    cardWidth: cardWidth,
                    titleLineLimit: titleLineLimit,
                    subtitleLineLimit: subtitleLineLimit,
                    onFocused: {
                        guard let rowId else { return }
                        RailFocusMemory.note(rowId: rowId, itemId: item.id)
                    },
                    action: { play(item) }
                )
                .prefersDefaultFocus(item.id == restoredId, in: rowScope)
                .onAppear {
                    PosterPrefetch.near(items: items, around: indexById[item.id] ?? 0, wide: true)
                }
            }
        }
        .focusScope(rowScope)
        .focusSection()
        .onAppear { hydrateRailFocus() }
        .onChange(of: items.map(\.id)) { _, _ in hydrateRailFocus() }
    }

    private var itemIndexById: [String: Int] {
        var map = [String: Int](minimumCapacity: items.count)
        for (index, item) in items.enumerated() { map[item.id] = index }
        return map
    }

    private func hydrateRailFocus() {
        guard let rowId else {
            restoredId = items.first?.id
            return
        }
        let map = Preferences.stringDictionary(.shellRailFocus)
        let id = ShellStateRestore.railFocus(in: map, rowId: rowId)
        if let id, items.contains(where: { $0.id == id }) {
            restoredId = id
        } else {
            restoredId = items.first?.id
        }
    }
}

struct WideCard: View {
    @Environment(\.cardFocusedAction) private var cardFocused
    @Environment(\.cardChrome) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: Item
    var upcoming = false
    var seriesArtwork = false
    var cardWidth: CGFloat? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 2
    var onFocused: (() -> Void)? = nil
    let action: () -> Void
    @State private var focused = false

    static let size = CGSize(
        width: EnglobedDesign.gridWidth4,
        height: EnglobedDesign.gridWidth4 * 9 / 16
    )
    static let seriesSize = size

    private var cardSize: CGSize {
        let width = cardWidth ?? EnglobedDesign.gridWidth4
        return CGSize(width: width, height: width * 9 / 16)
    }
    private var airs: Date? { upcoming ? parseDate(item.premiereDate) : nil }
    private var hidden: Bool {
        chrome.blurSpoilers && !chrome.lightMode && item.unstarted && !focused && !seriesArtwork
    }

    private var wideCardDetail: String {
        if item.isEpisode { return item.displayTitle }
        if let count = item.childCount, count > 0 { return L("%ld titles", count) }
        return item.productionYear.map(String.init) ?? ""
    }

    private var subtitle: String {
        if item.isYouTubeVideo {
            var parts: [String] = []
            if let channel = item.channelName, !channel.isEmpty { parts.append(channel) }
            parts.append(L("YouTube"))
            return parts.joined(separator: " · ")
        }
        let until = airs.map(untilLabel) ?? item.timeLeft
        return [wideCardDetail, until].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var progress: Double? {
        guard let value = item.userData?.playedPercentage, value > 0, item.userData?.played != true else {
            return nil
        }
        return value / 100
    }

    var body: some View {
        // Une vidéo YouTube n'a jamais le menu Stremio (bibliothèque, favoris) : le sien.
        if item.isYouTubeVideo {
            cardContent.youTubeResumeMenu(item: item, play: action)
        } else {
            cardContent.itemMenu(item)
        }
    }

    private var cardContent: some View {
        let progressValue = progress
        return MediaCard(
            title: item.isEpisode ? (item.seriesName ?? "") : (item.name ?? ""),
            subtitle: subtitle,
            systemImage: "play.rectangle",
            artworkURL: seriesArtwork
                ? ArtURL.seriesArtwork(item, height: Int(cardSize.height * 2))
                : ArtURL.still(item, height: Int(cardSize.height * 2)),
            shape: .video169,
            width: cardSize.width,
            progress: progressValue,
            progressAccessibilityLabel: progressValue.map { "\(Int(($0 * 100).rounded())) %" },
            topLeadingBadgeText: airs.map {
                $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(AppLanguage.locale))
            },
            titleLineLimit: titleLineLimit,
            subtitleLineLimit: subtitleLineLimit,
            accessibilityLabelText: wideCardAccessibilityLabel,
            onFocusChange: { isFocused in
                focused = isFocused
                if isFocused {
                    cardFocused(item)
                    onFocused?()
                }
            },
            action: action
        )
        .blur(radius: hidden ? 12 : 0, opaque: true)
        .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: hidden)
    }

    private var wideCardAccessibilityLabel: String {
        var parts: [String] = []
        if item.isEpisode {
            if let series = item.seriesName, !series.isEmpty { parts.append(series) }
            parts.append(item.displayTitle)
        } else if let name = item.name, !name.isEmpty {
            parts.append(name)
        }
        if let until = airs.map(untilLabel) ?? item.timeLeft { parts.append(until) }
        if let progress {
            parts.append("\(Int((progress * 100).rounded())) %")
        }
        return parts.joined(separator: ", ")
    }
}
