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

struct SortFilterBar: View {
    var filters: [ItemFilter] = []
    @Binding var filter: ItemFilter?
    var sorts: [SortKey] = []
    @Binding var sort: SortKey
    @Binding var descending: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            if !filters.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    SectionPills(
                        items: [SectionPills.Item(id: "all", title: L("All"))] + filters.map {
                            SectionPills.Item(id: $0.rawValue, title: $0.title)
                        },
                        selectedID: filter?.rawValue ?? "all",
                        onSelect: { id in
                            if id == "all" {
                                filter = nil
                            } else {
                                filter = ItemFilter(rawValue: id)
                            }
                        }
                    )
                    .padding(.vertical, EnglobedTheme.Design.space8)
                }
                .scrollClipDisabled()
                .focusSection()
            }
            if !sorts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    SectionPills(
                        items: sorts.map { option in
                            let selected = sort == option
                            let direction = descending ? L("Descending") : L("Ascending")
                            return SectionPills.Item(
                                id: option.rawValue,
                                title: option.title,
                                accessorySystemImage: selected ? (descending ? "arrow.down" : "arrow.up") : nil,
                                accessibilityLabel: selected ? "\(option.title), \(direction)" : option.title
                            )
                        },
                        selectedID: sort.rawValue,
                        onSelect: { id in
                            guard let option = SortKey(rawValue: id) else { return }
                            if sort == option {
                                descending.toggle()
                            } else {
                                sort = option
                                descending = option.startsDescending
                            }
                        }
                    )
                    .padding(.vertical, EnglobedTheme.Design.space8)
                }
                .scrollClipDisabled()
                .focusSection()
            }
        }
        .padding(.bottom, EnglobedTheme.Design.space24)
    }
}
