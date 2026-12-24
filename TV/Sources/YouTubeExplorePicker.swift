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
            HStack(spacing: MediaTheme.contentSpacing) {
                ForEach(categories) { category in
                    Button(category.title) {
                        onSelect(category)
                    }
                    .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: selection == category)))
                    .accessibilityAddTraits(selection == category ? .isSelected : AccessibilityTraits())
                }
            }
            .padding(.vertical, MediaTheme.focusReserve)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }
}
