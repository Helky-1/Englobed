import EnglobeDCore
import StremioKit
import SwiftUI
import TVServices
// MARK: - Home rows stack

struct HomeRowsStack: View {
    let merging: Bool
    let resume: [Item]
    let nextUp: [Item]
    let youTubeResume: [Item]
    let upcoming: [Item]
    let libraries: [HomeRow]
    let placeholders: [HomeCatalogPlaceholder]
    let play: (Item) -> Void
    let openShow: (Item) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.cardChrome) private var chrome

    private var libraryByID: [String: HomeRow] {
        Dictionary(libraries.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    /// Tant que les squelettes sont affichés, chaque catalogue garde sa place.
    /// Slots `unavailable` : retirés seulement s’ils n’ont pas de rangée (focus : pas de reorder des ids déjà chargés).
    private var catalogEntries: [HomeCatalogSlot] {
        if placeholders.isEmpty {
            return libraries.map { HomeCatalogSlot(id: $0.id, row: $0, placeholder: nil) }
        }
        return placeholders.compactMap { slot in
            if let row = libraryByID[slot.id] {
                return HomeCatalogSlot(id: slot.id, row: row, placeholder: slot)
            }
            if slot.unavailable { return nil }
            return HomeCatalogSlot(id: slot.id, row: nil, placeholder: slot)
        }
    }

    /// « Reprendre » unifié : Stremio (resume, nextUp selon le réglage) + YouTube,
    /// du plus récent au plus ancien. Sans YouTube, l'ordre historique est préservé.
    private var mergedResume: [Item] {
        if youTubeResume.isEmpty {
            return merging ? mergeRows(resume, nextUp) : resume
        }
        return merging ? mergeRows(resume, nextUp, youTubeResume) : mergeRows(resume, [], youTubeResume)
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: HomeCompactLayout.rowSpacing) {
            let continuing = mergedResume
            // Pas de bouton « Activity » ici — le rail / Continuer à regarder suffit.
            if !continuing.isEmpty {
                WideRow(
                    title: L("Resume"),
                    items: continuing,
                    seriesArtwork: true,
                    rowId: "home.continue",
                    cardWidth: HomeCompactLayout.wideCardWidth,
                    titleLineLimit: HomeCompactLayout.titleLineLimit,
                    subtitleLineLimit: HomeCompactLayout.subtitleLineLimit,
                    titleSpacing: HomeCompactLayout.titleSpacing,
                    verticalPadding: HomeCompactLayout.verticalPadding,
                    play: play
                ) { EmptyView() }
                    .id("home.continue")
            }
            if !merging && !nextUp.isEmpty {
                WideRow(
                    title: L("Next up"),
                    items: nextUp,
                    seriesArtwork: true,
                    rowId: "home.nextup",
                    cardWidth: HomeCompactLayout.wideCardWidth,
                    titleLineLimit: HomeCompactLayout.titleLineLimit,
                    subtitleLineLimit: HomeCompactLayout.subtitleLineLimit,
                    titleSpacing: HomeCompactLayout.titleSpacing,
                    verticalPadding: HomeCompactLayout.verticalPadding,
                    play: play
                ) { EmptyView() }
                    .id("home.nextup")
            }
            if !upcoming.isEmpty {
                WideRow(
                    title: L("Upcoming"),
                    items: upcoming,
                    upcoming: true,
                    cardWidth: HomeCompactLayout.wideCardWidth,
                    titleLineLimit: HomeCompactLayout.titleLineLimit,
                    subtitleLineLimit: HomeCompactLayout.subtitleLineLimit,
                    titleSpacing: HomeCompactLayout.titleSpacing,
                    verticalPadding: HomeCompactLayout.verticalPadding,
                    play: openShow
                ) { EmptyView() }
                    .id("home.upcoming")
            }
            ForEach(catalogEntries) { entry in
                catalogSlot(entry)
            }
        }
        .padding(.bottom, EnglobedDesign.space24)
        .focusSection()
    }

    @ViewBuilder
    private func catalogSlot(_ entry: HomeCatalogSlot) -> some View {
        let loaded = entry.row != nil
        Group {
            if let row = entry.row {
                ItemRow(
                    row: row,
                    cardWidth: HomeCompactLayout.posterWidth(for: chrome.posterSize),
                    wideCardWidth: HomeCompactLayout.wideCardWidth,
                    titleLineLimit: HomeCompactLayout.titleLineLimit,
                    subtitleLineLimit: HomeCompactLayout.subtitleLineLimit,
                    titleSpacing: HomeCompactLayout.titleSpacing,
                    verticalPadding: HomeCompactLayout.verticalPadding
                )
                    .equatable()
            } else if let placeholder = entry.placeholder {
                SkeletonRow(
                    title: placeholder.title,
                    wide: placeholder.wide,
                    cardWidth: compactCardWidth(for: placeholder.wide),
                    titleSpacing: HomeCompactLayout.titleSpacing,
                    verticalPadding: HomeCompactLayout.verticalPadding,
                    usesShelfPadding: true
                )
            }
        }
        .transition(.opacity)
        .animation(
            EnglobedDesign.animation(reduceMotion: reduceMotion, duration: EnglobedDesign.fadeBase),
            value: loaded
        )
    }

    private func compactCardWidth(for wide: Bool) -> CGFloat {
        wide
            ? HomeCompactLayout.wideCardWidth
            : HomeCompactLayout.posterWidth(for: chrome.posterSize)
    }
}

/// Une place de catalogue : rangée réelle, ou squelette qui occupe la même position.
struct HomeCatalogSlot: Identifiable {
    var id: String
    var row: HomeRow?
    var placeholder: HomeCatalogPlaceholder?
}
