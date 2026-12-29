import SwiftUI

struct VersionsFilterColumn: View {
    let item: Item
    let artworkURL: URL?
    let sourceCount: Int
    let allCount: Int
    let addons: [VersionAddonFilter]
    let selectedAddonID: String?
    let finished: Bool
    let refreshEnabled: Bool
    let refreshLoading: Bool
    let showRefreshDefaultFocus: Bool
    let scope: Namespace.ID
    let focusedFilterID: FocusState<String?>.Binding
    let isRefreshFocused: FocusState<Bool>.Binding
    let onSelectFilter: (String) -> Void
    let onRefresh: () -> Void

    private var title: String {
        item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            RefonteArtworkView(
                url: artworkURL,
                systemImage: "photo",
                targetSize: CGSize(width: 200, height: 300)
            )
            .frame(width: 200, height: 300)
            .clipShape(RoundedRectangle(cornerRadius: EnglobedDesign.thumbnailRadius, style: .continuous))

            Text(title)
                .font(EnglobedDesign.font(.title2, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 480, alignment: .leading)

            if let subtitle = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init) {
                Text(subtitle)
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(finished ? L("Sources: %ld", sourceCount) : L("Finding versions"))
                .font(EnglobedDesign.font(.body, .medium))
                .foregroundStyle(EnglobedDesign.secondaryText)

            refreshButton
            filterList
        }
        .frame(width: 480)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .focusSection()
    }

    private var refreshButton: some View {
        Button(action: onRefresh) {
            HStack(spacing: EnglobedDesign.space16) {
                if refreshLoading {
                    ProgressView()
                        .frame(width: 32, height: 32)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(EnglobedDesign.icon(32, .semibold))
                }
                Text(L("Refresh"))
                    .font(EnglobedDesign.font(.body, .bold))
                    .lineLimit(1)
            }
            .padding(.horizontal, EnglobedDesign.space24)
            .frame(minHeight: 64)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .capsule,
                appearance: .glass,
                showsBorder: false
            )
        )
        .disabled(!refreshEnabled)
        .focused(isRefreshFocused)
        .prefersDefaultFocus(showRefreshDefaultFocus, in: scope)
        .accessibilityLabel(L("Refresh"))
    }

    private var filterList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                VersionFilterRow(
                    id: "",
                    title: L("All"),
                    count: allCount,
                    isSelected: selectedAddonID == nil,
                    focusedID: focusedFilterID,
                    action: { onSelectFilter("") }
                )
                ForEach(addons) { addon in
                    VersionFilterRow(
                        id: addon.id,
                        title: addon.name,
                        count: addon.count,
                        isSelected: selectedAddonID == addon.id,
                        focusedID: focusedFilterID,
                        action: { onSelectFilter(addon.id) }
                    )
                }
            }
            .padding(.vertical, EnglobedDesign.space8)
        }
        .scrollClipDisabled()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusSection()
    }
}
