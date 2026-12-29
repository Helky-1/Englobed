import EnglobeDCore
import Network
import Observation
import SwiftUI

/// Reachabilité réseau légère (hors ligne) — pas de secrets.
@Observable
@MainActor
final class NetworkReachability {
    static let shared = NetworkReachability()

    private(set) var isOnline = true

    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private let queue = DispatchQueue(label: "englobed.reachability")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isOnline = path.status == .satisfied
            }
        }
        monitor.start(queue: queue)
    }
}

/// Rangée squelette : même titre, espacement et hauteur de carte que `ItemRow` / `WideRow`.
/// `title == nil` : barre grise (manifestes encore inconnus). Les cartes ne prennent pas le focus.
struct SkeletonRow: View {
    @Environment(\.cardChrome) private var chrome
    var title: String?
    var wide: Bool
    var cardWidth: CGFloat? = nil
    var titleSpacing: CGFloat = EnglobedDesign.space24
    var verticalPadding: CGFloat = EnglobedDesign.space24
    var usesShelfPadding = false

    private var cardCount: Int {
        wide ? 4 : PosterLink.columnCount(chrome.posterSize)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: titleSpacing) {
            Group {
                if let title {
                    SectionHeader(title)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(EnglobedDesign.skeletonSurface)
                        .frame(width: 240, height: 38)
                }
            }
            HStack(alignment: .top, spacing: EnglobedDesign.columnSpacing) {
                ForEach(0..<cardCount, id: \.self) { _ in
                    EnglobedSkeletonView(
                        style: wide ? .videoCard : .poster,
                        width: cardWidth ?? (wide
                            ? EnglobedDesign.gridWidth4
                            : PosterLink.width(chrome.posterSize))
                    )
                }
            }
            .padding(.vertical, usesShelfPadding ? verticalPadding : 0)
        }
        .padding(.vertical, usesShelfPadding ? 0 : verticalPadding)
        .accessibilityHidden(true)
    }
}

struct HomeCatalogSkeletonList: View {
    var placeholders: [HomeCatalogPlaceholder]
    var wideCardWidth: CGFloat? = nil
    var posterWidth: CGFloat? = nil
    var rowSpacing: CGFloat = EnglobedDesign.rowSpacing
    var titleSpacing: CGFloat = EnglobedDesign.space24
    var verticalPadding: CGFloat = EnglobedDesign.space24
    var usesShelfPadding = false

    var body: some View {
        VStack(alignment: .leading, spacing: rowSpacing) {
            if placeholders.isEmpty {
                ForEach(0..<3, id: \.self) { _ in
                    SkeletonRow(
                        title: nil,
                        wide: false,
                        cardWidth: posterWidth,
                        titleSpacing: titleSpacing,
                        verticalPadding: verticalPadding,
                        usesShelfPadding: usesShelfPadding
                    )
                }
            } else {
                ForEach(placeholders) { slot in
                    SkeletonRow(
                        title: slot.title,
                        wide: slot.wide,
                        cardWidth: cardWidth(for: slot.wide),
                        titleSpacing: titleSpacing,
                        verticalPadding: verticalPadding,
                        usesShelfPadding: usesShelfPadding
                    )
                }
            }
        }
        .padding(.bottom, EnglobedDesign.space24)
    }

    private func cardWidth(for wide: Bool) -> CGFloat? {
        if wide { return wideCardWidth }
        return posterWidth
    }
}

/// Helper pour brancher `ContentPhaseResolver` depuis les vues.
enum ScreenContentState {
    static func phase(
        isOffline: Bool,
        hasContent: Bool,
        isLoading: Bool,
        error: String?
    ) -> ContentPhase {
        ContentPhaseResolver.resolve(
            isOffline: isOffline,
            hasContent: hasContent,
            isLoading: isLoading,
            hasError: error != nil
        )
    }
}
