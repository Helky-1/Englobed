import SwiftUI
import YouTubeKit

struct YouTubeSearchFiltersView: View {
    let selection: YouTubeSearchFilter
    let onSelect: (YouTubeSearchFilter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            ScrollView(.horizontal) {
                HStack(spacing: MediaTheme.contentSpacing) {
                    ForEach(YouTubeSearchFilter.allCases, id: \.rawValue) { filter in
                        Button(filter.title) {
                            onSelect(filter)
                        }
                        .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: selection == filter)))
                        .accessibilityAddTraits(selection == filter ? .isSelected : AccessibilityTraits())
                    }
                }
                .padding(.vertical, MediaTheme.focusReserve)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .focusSection()
    }
}
