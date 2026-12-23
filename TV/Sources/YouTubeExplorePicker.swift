import SwiftUI
import YouTubeKit

struct YouTubeExplorePicker: View {
    let selection: YouTubeExploreCategory
    let onSelect: (YouTubeExploreCategory) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(12)) {
                ForEach(YouTubeExploreCategory.allCases) { category in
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
