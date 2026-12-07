import EnglobeDCore
import StremioKit
import SwiftUI
import TVServices
// MARK: - Home rows stack

struct HomeRowsStack: View {
    let merging: Bool
    let resume: [Item]
    let nextUp: [Item]
    let upcoming: [Item]
    let libraries: [HomeRow]
    let placeholders: [HomeCatalogPlaceholder]
    let play: (Item) -> Void
    let openShow: (Item) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    var body: some View {
        LazyVStack(alignment: .leading, spacing: Theme.px(40)) {
            let continuing = merging ? mergeRows(resume, nextUp) : resume
            // Pas de bouton « Activity » ici — le rail / Continuer à regarder suffit.
            if !continuing.isEmpty {
                WideRow(title: L("Continue watching"), items: continuing, seriesArtwork: true, rowId: "home.continue", play: play) { EmptyView() }
                    .id("home.continue")
            }
            if !merging && !nextUp.isEmpty {
                WideRow(title: L("Next up"), items: nextUp, seriesArtwork: true, rowId: "home.nextup", play: play) { EmptyView() }
                    .id("home.nextup")
            }
            if !upcoming.isEmpty {
                WideRow(title: L("Upcoming"), items: upcoming, upcoming: true, play: openShow) { EmptyView() }
                    .id("home.upcoming")
            }
            ForEach(catalogEntries) { entry in
                catalogSlot(entry)
            }
        }
        // Même marge haute que `PageTitle` (Découvrir). Le shell décale déjà la page
        // sous la barre (`topBarInset`) et à droite du rail (`railInset`).
        .padding(.top, Theme.px(40))
        .padding(.bottom, Theme.px(64))
        .focusSection()
    }

    @ViewBuilder
    private func catalogSlot(_ entry: HomeCatalogSlot) -> some View {
        let loaded = entry.row != nil
        Group {
            if let row = entry.row {
                ItemRow(row: row)
                    .equatable()
            } else if let placeholder = entry.placeholder {
                SkeletonRow(title: placeholder.title, wide: placeholder.wide)
            }
        }
        .transition(.opacity)
        .animation(reduceMotion ? nil : Motion.ease(Motion.fast), value: loaded)
    }
}

/// Une place de catalogue : rangée réelle, ou squelette qui occupe la même position.
struct HomeCatalogSlot: Identifiable {
    var id: String
    var row: HomeRow?
    var placeholder: HomeCatalogPlaceholder?
}
