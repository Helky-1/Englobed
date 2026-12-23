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
                        .buttonStyle(SoftPillStyle(selected: selection == filter))
                        .accessibilityAddTraits(selection == filter ? .isSelected : AccessibilityTraits())
                    }
                }
            }
            .scrollIndicators(.hidden)
            Text(L("Date and duration filters are unavailable because their API parameters aren't validated."))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
        }
        .focusSection()
    }
}
