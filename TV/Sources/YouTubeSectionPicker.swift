import SwiftUI

struct YouTubeSectionPicker: View {
    let selection: YouTubeBrowserSection
    let onSelect: (YouTubeBrowserSection) -> Void

    @FocusState private var focusedSection: YouTubeBrowserSection?
    @State private var restoredSection: YouTubeBrowserSection?

    init(
        selection: YouTubeBrowserSection,
        onSelect: @escaping (YouTubeBrowserSection) -> Void
    ) {
        self.selection = selection
        self.onSelect = onSelect
        _restoredSection = State(
            initialValue: YouTubeFocusCache.id(for: "youtube-section")
                .flatMap(YouTubeBrowserSection.init(rawValue:))
        )
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(12)) {
                ForEach(YouTubeBrowserSection.allCases) { section in
                    Button(section.title) {
                        select(section)
                    }
                    .buttonStyle(UnifiedPillStyle(current: selection == section))
                    .focused($focusedSection, equals: section)
                    .accessibilityAddTraits(selection == section ? .isSelected : AccessibilityTraits())
                }
            }
            .padding(.vertical, Theme.px(4))
            .defaultFocus($focusedSection, restoredSection ?? selection)
            .onChange(of: focusedSection) { _, newValue in
                YouTubeFocusCache.remember(newValue?.rawValue, for: "youtube-section")
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }

    private func select(_ section: YouTubeBrowserSection) {
        YouTubeFocusCache.remember(section.rawValue, for: "youtube-section")
        onSelect(section)
    }
}
