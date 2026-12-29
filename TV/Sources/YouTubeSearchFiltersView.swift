import SwiftUI
import YouTubeKit

struct YouTubeSearchFiltersView: View {
    let selection: YouTubeSearchFilter
    let onSelect: (YouTubeSearchFilter) -> Void

    var body: some View {
        SectionPills(
            items: YouTubeSearchFilter.allCases.map {
                SectionPills.Item(id: $0.rawValue, title: $0.title)
            },
            selectedID: selection.rawValue,
            prefersSelectedFocus: true,
            onSelect: { id in
                guard let filter = YouTubeSearchFilter(rawValue: id) else { return }
                onSelect(filter)
            }
        )
        .padding(.vertical, EnglobedDesign.space8)
        .focusSection()
    }
}
