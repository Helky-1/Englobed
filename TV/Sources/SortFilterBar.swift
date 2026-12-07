import SwiftUI

enum SortKey: String, CaseIterable {
    case name, added, released, rating, runtime

    var title: String {
        switch self {
        case .name: return L("Name")
        case .added: return L("Date added")
        case .released: return L("Release date")
        case .rating: return L("Rating")
        case .runtime: return L("Runtime")
        }
    }

    /// Names read A to Z first; the rest newest, highest or longest first.
    var startsDescending: Bool { self != .name }
}

enum ItemFilter: String, CaseIterable {
    case unplayed, resumable, played, favorite

    var title: String {
        switch self {
        case .unplayed: return L("Unwatched")
        case .resumable: return L("In progress")
        case .played: return L("Watched")
        case .favorite: return L("Favourites")
        }
    }
}

/// Pills for a page's filters and sorts: choosing the sort it's on turns its direction round.
struct SortFilterBar: View {
    var filters: [ItemFilter] = []
    @Binding var filter: ItemFilter?
    var sorts: [SortKey] = []
    @Binding var sort: SortKey
    @Binding var descending: Bool

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(8)) {
                if !filters.isEmpty {
                    Button(L("All")) { filter = nil }
                        .buttonStyle(SoftPillStyle(selected: filter == nil))
                    ForEach(filters, id: \.self) { option in
                        Button(option.title) { filter = option }
                            .buttonStyle(SoftPillStyle(selected: filter == option))
                    }
                }
                if !filters.isEmpty && !sorts.isEmpty {
                    Rectangle().fill(.white.opacity(0.15)).frame(width: Theme.px(1), height: Theme.px(24))
                        .padding(.horizontal, Theme.px(8))
                }
                ForEach(sorts, id: \.self) { option in
                    Button {
                        if sort == option { descending.toggle() } else {
                            sort = option
                            descending = option.startsDescending
                        }
                    } label: {
                        HStack(spacing: Theme.px(4)) {
                            Text(option.title)
                            if sort == option {
                                Image(systemName: descending ? "arrow.down" : "arrow.up")
                                    .font(Theme.symbol(11, weight: .semibold))
                            }
                        }
                    }
                    .buttonStyle(SoftPillStyle(selected: sort == option))
                }
            }
            .pagePadding()
            .padding(.vertical, Theme.px(8))
        }
        .scrollClipDisabled()
        .focusSection()
    }
}
