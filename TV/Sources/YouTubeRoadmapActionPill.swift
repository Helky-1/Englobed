import SwiftUI

struct YouTubeRoadmapActionPill: View {
    let title: String
    let id: String
    var defaultFocusID: String? = nil
    let action: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            SectionPills(
                items: [SectionPills.Item(id: id, title: title)],
                selectedID: nil,
                defaultFocusID: defaultFocusID,
                onSelect: { _ in action() }
            )
            .padding(.vertical, EnglobedTheme.Design.space8)
        }
        .scrollClipDisabled()
        .focusSection()
    }
}

#if DEBUG
#Preview {
    YouTubeRoadmapActionPill(title: L("Load more"), id: "load-more", action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
