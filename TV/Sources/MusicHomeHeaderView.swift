import SwiftUI
import YouTubeMusicKit

struct MusicHomeHeaderView: View {
    let store: MusicStore
    let legacy: Bool
    let queueFocus: FocusState<Bool>.Binding
    let onRefresh: () -> Void
    let onOpenQueue: () -> Void

    var body: some View {
        if legacy {
            legacyHeader
        } else {
            compactHeader
        }
    }

    private var compactHeader: some View {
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

    private var legacyHeader: some View {
        VStack(alignment: .leading, spacing: MediaTheme.sectionSpacing) {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
                .pagePadding()
                .padding(.top, 60)
            sectionPicker
                .pagePadding()
                .focusSection()
            HStack {
                Spacer()
                refreshButton
                queueButton
            }
            .pagePadding()
            .focusSection()
        }
    }

    @ViewBuilder
    private var title: some View {
        if legacy {
            Text(L("YouTube Music"))
                .font(MediaTheme.font(.pageTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
                .lineLimit(1)
        } else {
            Text(L("YouTube Music"))
                .font(EnglobedTheme.Design.font(.title2, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var sectionPicker: some View {
        if legacy {
            HStack(spacing: MediaTheme.contentSpacing) {
                ForEach(MusicStore.Section.allCases, id: \.rawValue) { section in
                    Button {
                        store.select(section)
                    } label: {
                        Text(sectionTitle(section))
                    }
                    .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: store.section == section)))
                }
            }
            .padding(.vertical, MediaTheme.focusReserve)
        } else {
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
    }

    @ViewBuilder
    private var refreshButton: some View {
        if legacy {
            Button(L("Refresh"), systemImage: "arrow.clockwise", action: onRefresh)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
        } else {
            CircleGlassButton(
                label: L("Refresh"),
                systemImage: "arrow.clockwise",
                size: 68,
                action: onRefresh
            )
        }
    }

    @ViewBuilder
    private var queueButton: some View {
        if legacy {
            Button(L("Queue"), systemImage: "list.bullets", action: onOpenQueue)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .focused(queueFocus)
        } else {
            CircleGlassButton(
                label: L("Queue"),
                systemImage: "list.bullets",
                size: 68,
                action: onOpenQueue
            )
            .focused(queueFocus)
        }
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
