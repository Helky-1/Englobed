import SwiftUI

struct YouTubeHomeNavigationView: View {
    let selection: YouTubeBrowserSection
    let onSelect: (YouTubeBrowserSection) -> Void

    private static let sections: [YouTubeBrowserSection] = [
        .home, .subscriptions, .explore, .library
    ]

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            SectionPills(
                items: Self.sections.map {
                    SectionPills.Item(id: $0.rawValue, title: $0.title)
                },
                selectedID: selection.rawValue,
                selectionColor: .white,
                prefersSelectedFocus: true,
                onSelect: { id in
                    guard let section = YouTubeBrowserSection(rawValue: id) else { return }
                    select(section)
                }
            )
            Spacer(minLength: 0)
        }
        .focusSection()
    }

    private func select(_ section: YouTubeBrowserSection) {
        YouTubeFocusCache.remember(section.rawValue, for: "youtube-roadmap-section")
        onSelect(section)
    }
}
