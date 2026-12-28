import SwiftUI

struct YouTubeSectionPicker: View {
    let selection: YouTubeTab
    let onSelect: (YouTubeTab) -> Void

    @FocusState private var focusedSection: YouTubeTab?
    @State private var restoredSection: YouTubeTab?

    init(
        selection: YouTubeTab,
        onSelect: @escaping (YouTubeTab) -> Void
    ) {
        self.selection = selection
        self.onSelect = onSelect
        _restoredSection = State(
            initialValue: YouTubeFocusCache.id(for: "youtube-section")
                .flatMap(YouTubeTab.init(rawValue:))
        )
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                ForEach(YouTubeTab.allCases) { section in
                    Button(section.title) {
                        select(section)
                    }
                    .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: selection == section)))
                    .focused($focusedSection, equals: section)
                    .accessibilityAddTraits(selection == section ? .isSelected : AccessibilityTraits())
                }
            }
            .padding(.vertical, MediaTheme.focusReserve)
            .defaultFocus($focusedSection, restoredSection ?? selection)
            .onChange(of: focusedSection) { _, newValue in
                YouTubeFocusCache.remember(newValue?.rawValue, for: "youtube-section")
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }

    private func select(_ section: YouTubeTab) {
        YouTubeFocusCache.remember(section.rawValue, for: "youtube-section")
        onSelect(section)
    }
}
