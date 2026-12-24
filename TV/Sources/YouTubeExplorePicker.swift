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
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(12)) {
                ForEach(categories) { category in
                    Button(category.title) {
                        onSelect(category)
                    }
                    .buttonStyle(UnifiedPillStyle(current: selection == category))
                    .accessibilityAddTraits(selection == category ? .isSelected : AccessibilityTraits())
                }
            }
            .padding(.vertical, Theme.px(4))
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }
}
