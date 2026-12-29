import SwiftUI
import TwitchKit

struct TwitchCard: View {
    let item: Item
    let action: () -> Void

    private var viewersLabel: String? {
        guard !item.isTwitchGame, let raw = item.channelNumber, let count = Int(raw) else { return nil }
        return TwitchItemBridge.compactViewersLabel(count)
    }

    private var categoryLabel: String? {
        guard !item.isTwitchGame else { return nil }
        let overview = item.overview?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !overview.isEmpty else { return nil }
        if let viewersLabel {
            let suffix = " · \(viewersLabel) viewers"
            if overview.hasSuffix(suffix) {
                let category = String(overview.dropLast(suffix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return category.isEmpty ? nil : category
            }
        }
        return overview
    }

    private var accessibilityText: String {
        let parts: [String?] = item.isTwitchGame
            ? [item.name]
            : [item.seriesName, item.name, item.overview, L("Direct")]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    @ViewBuilder
    var body: some View {
        let card = MediaCard(
            title: item.name ?? "",
            subtitle: item.isTwitchGame ? "" : (item.seriesName ?? ""),
            footnote: categoryLabel,
            systemImage: item.isTwitchGame ? "gamecontroller" : "play.rectangle",
            artworkURL: item.isTwitchGame ? ArtURL.poster(item, height: 512) : ArtURL.still(item, height: 512),
            shape: item.isTwitchGame ? .poster23 : .video169,
            width: item.isTwitchGame
                ? EnglobedTheme.Design.gridWidth6
                : EnglobedTheme.Design.gridWidth4,
            badgeText: item.isTwitchGame ? nil : L("Direct"),
            topTrailingBadgeText: viewersLabel,
            cornerSystemImage: viewersLabel == nil ? nil : "person.2.fill",
            isLive: !item.isTwitchGame,
            accessibilityLabelText: accessibilityText,
            action: action
        )
        if item.isTwitchGame {
            card
        } else {
            card.accessibilityHint(L("Play"))
        }
    }
}
