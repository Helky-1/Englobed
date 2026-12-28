import SwiftUI
import YouTubeKit

struct YouTubeExplorePicker: View {
    let selection: YouTubeExploreCategory
    let categories: [YouTubeExploreCategory]
    let onSelect: (YouTubeExploreCategory) -> Void
    var presentation: YouTubePresentationMode = .legacy

    init(
        selection: YouTubeExploreCategory,
        categories: [YouTubeExploreCategory] = YouTubeExploreCategory.allCases,
        onSelect: @escaping (YouTubeExploreCategory) -> Void,
        presentation: YouTubePresentationMode = .legacy
    ) {
        self.selection = selection
        self.categories = categories
        self.onSelect = onSelect
        self.presentation = presentation
    }

    var body: some View {
        if presentation == .roadmap {
            ScrollView(.horizontal, showsIndicators: false) {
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
                .padding(.vertical, EnglobedTheme.Design.space8)
            }
            .scrollClipDisabled()
            .focusSection()
        } else {
            legacyContent
        }
    }

    private var legacyContent: some View {
        ScrollView(.horizontal) {
            HStack(spacing: EnglobedTheme.Design.space16) {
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
