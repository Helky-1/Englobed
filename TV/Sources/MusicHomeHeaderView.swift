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
        HStack(alignment: .center, spacing: MediaTheme.contentSpacing) {
            title
            sectionPicker
            Spacer(minLength: MediaTheme.contentSpacing)
            refreshButton
            queueButton
        }
        .pagePadding()
        .padding(.top, 60)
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

    private var title: some View {
        Text(L("YouTube Music"))
            .font(MediaTheme.font(.pageTitle, .semibold))
            .foregroundStyle(MediaTheme.textPrimary)
            .lineLimit(1)
    }

    private var sectionPicker: some View {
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
    }

    @ViewBuilder
    private var refreshButton: some View {
        if legacy {
            Button(L("Refresh"), systemImage: "arrow.clockwise", action: onRefresh)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
        } else {
            Button(L("Refresh"), systemImage: "arrow.clockwise", action: onRefresh)
                .labelStyle(.iconOnly)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .accessibilityLabel(Text(L("Refresh")))
        }
    }

    @ViewBuilder
    private var queueButton: some View {
        if legacy {
            Button(L("Queue"), systemImage: "list.bullets", action: onOpenQueue)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .focused(queueFocus)
        } else {
            Button(L("Queue"), systemImage: "list.bullets", action: onOpenQueue)
                .labelStyle(.iconOnly)
                .buttonStyle(MediaButtonStyle(kind: .secondary))
                .accessibilityLabel(Text(L("Queue")))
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
