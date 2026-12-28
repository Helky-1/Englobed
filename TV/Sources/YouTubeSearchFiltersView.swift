import SwiftUI
import YouTubeKit

struct YouTubeSearchFiltersView: View {
    let selection: YouTubeSearchFilter
    let onSelect: (YouTubeSearchFilter) -> Void
    var presentation: YouTubePresentationMode = .legacy

    var body: some View {
        if presentation == .roadmap {
            ScrollView(.horizontal, showsIndicators: false) {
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
                .padding(.vertical, EnglobedTheme.Design.space8)
            }
            .scrollClipDisabled()
            .focusSection()
        } else {
            legacyContent
        }
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            ScrollView(.horizontal) {
                HStack(spacing: EnglobedTheme.Design.space16) {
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
