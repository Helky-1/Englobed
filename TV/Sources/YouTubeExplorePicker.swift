import SwiftUI
import YouTubeKit

struct YouTubeExplorePicker: View {
    let selection: YouTubeExploreCategory
    let categories: [YouTubeExploreCategory]
    let onSelect: (YouTubeExploreCategory) -> Void

    init(
        selection: YouTubeExploreCategory,
        categories: [YouTubeExploreCategory] = YouTubeExploreCategory.allCases,
        onSelect: @escaping (YouTubeExploreCategory) -> Void
    ) {
        self.selection = selection
        self.categories = categories
        self.onSelect = onSelect
    }

    var body: some View {
        SectionPills(
            items: categories.map {
                SectionPills.Item(id: $0.rawValue, title: $0.title)
            },
            selectedID: selection.rawValue,
            prefersSelectedFocus: true,
            onSelect: { id in
                guard let category = YouTubeExploreCategory(rawValue: id) else { return }
                onSelect(category)
            }
        )
        .padding(.vertical, EnglobedDesign.space8)
        .focusSection()
    }
}
