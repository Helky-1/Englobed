import SwiftUI
import YouTubeKit

struct YouTubeSearchFiltersView: View {
    let selection: YouTubeSearchFilter
    let onSelect: (YouTubeSearchFilter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            ScrollView(.horizontal) {
                HStack(spacing: Theme.px(12)) {
                    ForEach(YouTubeSearchFilter.allCases, id: \.rawValue) { filter in
                        Button(filter.title) {
                            onSelect(filter)
                        }
                        .buttonStyle(UnifiedPillStyle(current: selection == filter))
                        .accessibilityAddTraits(selection == filter ? .isSelected : AccessibilityTraits())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .focusSection()
    }
}
