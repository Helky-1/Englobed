import SwiftUI
import YouTubeMusicKit

struct MusicHomeHeaderView: View {
    let store: MusicStore
    let queueFocus: FocusState<Bool>.Binding
    let onRefresh: () -> Void
    let onOpenQueue: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: EnglobedTheme.Design.space24) {
            title
            sectionPicker
            Spacer(minLength: EnglobedTheme.Design.space24)
            refreshButton
            queueButton
        }
        .pagePadding()
        .focusSection()
    }

    private var title: some View {
        Text(L("YouTube Music"))
            .font(EnglobedTheme.Design.font(.title2, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            SectionPills(
                items: MusicStore.Section.allCases.map {
                    SectionPills.Item(id: $0.rawValue, title: sectionTitle($0))
                },
                selectedID: store.section.rawValue,
                prefersSelectedFocus: true,
                onSelect: { id in
                    guard let section = MusicStore.Section(rawValue: id) else { return }
                    store.select(section)
                }
            )
            .padding(.vertical, EnglobedTheme.Design.space8)
        }
        .scrollClipDisabled()
    }

    private var refreshButton: some View {
        CircleGlassButton(
            label: L("Refresh"),
            systemImage: "arrow.clockwise",
            size: 68,
            action: onRefresh
        )
    }

    private var queueButton: some View {
        CircleGlassButton(
            label: L("Queue"),
            systemImage: "list.bullets",
            size: 68,
            action: onOpenQueue
        )
        .focused(queueFocus)
    }

    private func sectionTitle(_ section: MusicStore.Section) -> String {
        switch section {
        case .home: return L("Home")
        case .explore: return L("Explore")
        case .search: return L("Search")
        case .favorites: return L("Library")
        }
    }
}
