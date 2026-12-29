import StremioKit
import SwiftUI

struct VersionsSourceList: View {
    let shownRows: [VersionRow]
    let recommendedRow: VersionRow?
    let groups: [VersionGroup]
    let hasAnyRows: Bool
    let selectedAddonID: String?
    let finished: Bool
    let error: String?
    let partialLoadWarning: String?
    let noApplicableAddonsMessage: String?
    let opening: String?
    let resumedVersionID: String?
    let defaultVersionID: String?
    let scope: Namespace.ID
    let focusedVersionID: FocusState<String?>.Binding
    let onOpen: (StreamOption) -> Void
    let onRefresh: () -> Void
    let onShowAll: () -> Void

    private var emptyMessage: String {
        L("No playable versions found. Only streams with a link play: use debrid or Usenet.")
    }

    @ViewBuilder
    var body: some View {
        if !shownRows.isEmpty {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: EnglobedDesign.space32) {
                    if let recommendedRow {
                        versionRow(recommendedRow, isRecommended: true)
                    }
                    ForEach(groups) { group in
                        LazyVStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                            SectionHeader(group.title)
                            ForEach(group.rows) { row in
                                versionRow(row)
                            }
                        }
                    }
                }
                .padding(.vertical, EnglobedDesign.space24)
            }
            .scrollClipDisabled()
            .focusSection()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if selectedAddonID != nil, hasAnyRows {
            EnglobedMessageStateView(
                kind: .empty,
                message: finished ? emptyMessage : L("Searching your addons…"),
                actionTitle: L("All"),
                onAction: onShowAll
            )
        } else if let noApplicableAddonsMessage {
            EnglobedMessageStateView(
                kind: .empty,
                message: noApplicableAddonsMessage,
                actionTitle: L("Refresh"),
                onAction: onRefresh
            )
        } else if let error {
            EnglobedMessageStateView(
                kind: .error,
                message: error,
                actionTitle: L("Try again"),
                onAction: onRefresh
            )
        } else if finished {
            EnglobedMessageStateView(
                kind: .empty,
                message: partialLoadWarning.map { "\(emptyMessage) \($0)" } ?? emptyMessage,
                actionTitle: L("Refresh"),
                onAction: onRefresh
            )
        } else {
            VersionsSkeletonList()
        }
    }

    private func versionRow(_ row: VersionRow, isRecommended: Bool = false) -> some View {
        VersionRowView(
            row: row,
            opening: opening == row.id,
            isResume: resumedVersionID == row.id,
            isRecommended: isRecommended,
            focusedID: focusedVersionID,
            action: { onOpen(row.option) }
        )
        .disabled(opening != nil)
        .prefersDefaultFocus(row.id == defaultVersionID, in: scope)
    }
}
