import SwiftUI

struct YouTubeHomeNavigationView: View {
    let selection: YouTubeBrowserSection
    let onSelect: (YouTubeBrowserSection) -> Void

    @FocusState private var focusedSection: YouTubeBrowserSection?
    @FocusState private var searchFocused: Bool

    private static let sections: [YouTubeBrowserSection] = [
        .home, .subscriptions, .explore, .library
    ]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: MediaTheme.contentSpacing) {
                ForEach(Self.sections) { section in
                    Button(section.title) {
                        select(section)
                    }
                    .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: selection == section)))
                    .focused($focusedSection, equals: section)
                    .accessibilityAddTraits(
                        selection == section ? .isSelected : AccessibilityTraits()
                    )
                }
                Button(L("Search"), systemImage: "magnifyingglass") {
                    select(.search)
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: selection == .search)))
                .focused($searchFocused)
                .accessibilityAddTraits(
                    selection == .search ? .isSelected : AccessibilityTraits()
                )
            }
            .padding(.vertical, MediaTheme.focusReserve)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
        .onChange(of: focusedSection) { _, newValue in
            YouTubeFocusCache.remember(newValue?.rawValue, for: "youtube-roadmap-section")
        }
    }

    private func select(_ section: YouTubeBrowserSection) {
        YouTubeFocusCache.remember(section.rawValue, for: "youtube-roadmap-section")
        onSelect(section)
    }
}
