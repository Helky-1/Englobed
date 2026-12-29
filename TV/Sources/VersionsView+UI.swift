import SwiftUI

extension VersionsView {
    var versionsContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            header
            addonBar
            list
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            if let line = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init) {
                Text(line)
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: EnglobedDesign.space16) {
                Text(finished ? L("%ld versions", filteredRows.count) : L("Finding versions"))
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                Spacer(minLength: EnglobedDesign.space16)
                CircleGlassButton(
                    label: L("Search again"),
                    systemImage: "arrow.triangle.2.circlepath",
                    size: 68,
                    isEnabled: finished || error != nil || !rows.isEmpty,
                    isLoading: !finished && error == nil && rows.isEmpty,
                    action: { Task { await load(refresh: true) } }
                )
            }
            .focusSection()
            if let message = error ?? partialLoadWarning, !rows.isEmpty {
                HStack(spacing: EnglobedDesign.space16) {
                    Text(message)
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.error)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let failedOption {
                        Button(L("Try again")) {
                            requestOpen(failedOption)
                        }
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space8)
                        .buttonStyle(
                            RefonteCommandButtonStyle(
                                shape: .capsule,
                                appearance: .prominent,
                                showsBorder: false
                            )
                        )
                        .disabled(opening != nil)
                    }
                }
            }
            if let resumeMs {
                SectionPills(
                    items: [
                        SectionPills.Item(id: "resume", title: L("Resume from %@", clock(resumeMs))),
                        SectionPills.Item(id: "start", title: L("From the start"))
                    ],
                    selectedID: fromStart ? "start" : "resume",
                    onSelect: { fromStart = $0 == "start" }
                )
                .focusSection()
            }
        }
    }

    @ViewBuilder
    private var addonBar: some View {
        let tabs = addons
        if tabs.count > 1 {
            SectionPills(
                items: [SectionPills.Item(id: "", title: L("All"))] + tabs.map {
                    SectionPills.Item(id: $0.id, title: $0.name)
                },
                selectedID: selectedAddonID ?? "",
                onSelect: { id in
                    selectedAddonID = id.isEmpty ? nil : id
                }
            )
            .padding(.vertical, EnglobedDesign.space8)
            .focusSection()
        }
    }

    @ViewBuilder
    private var list: some View {
        let shown = filteredRows
        let hideAddonName = selectedAddonID != nil
        let emptyMessage = L("No playable versions found. Only streams with a link play: use debrid or Usenet.")
        if !shown.isEmpty {
            ScrollView {
                LazyVStack(spacing: EnglobedDesign.space16) {
                    ForEach(shown) { row in
                        VersionRowView(
                            row: row,
                            opening: opening == row.id,
                            showsAddonName: !hideAddonName,
                            isResume: resumedVersionID == row.id,
                            action: { requestOpen(row.option) }
                        )
                        .disabled(opening != nil)
                        .prefersDefaultFocus(row.id == defaultVersionID, in: versionsScope)
                    }
                }
                .padding(.horizontal, EnglobedDesign.space40)
                .padding(.vertical, EnglobedDesign.space24)
            }
            .focusSection()
            .focusScope(versionsScope)
            .prefersDefaultFocus(true, in: versionsScope)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if selectedAddonID != nil, !rows.isEmpty {
            EnglobedMessageStateView(
                kind: .empty,
                message: finished ? emptyMessage : L("Searching your addons…"),
                actionTitle: L("All"),
                onAction: { selectedAddonID = nil }
            )
        } else if let noApplicableAddonsMessage {
            EnglobedMessageStateView(
                kind: .empty,
                message: noApplicableAddonsMessage,
                actionTitle: L("Search again"),
                onAction: { Task { await load(refresh: true) } }
            )
        } else if let error {
            EnglobedMessageStateView(
                kind: .error,
                message: error,
                actionTitle: L("Try again"),
                onAction: { Task { await load(refresh: true) } }
            )
        } else if finished {
            EnglobedMessageStateView(
                kind: .empty,
                message: partialLoadWarning.map { "\(emptyMessage) \($0)" } ?? emptyMessage,
                actionTitle: L("Search again"),
                onAction: { Task { await load(refresh: true) } }
            )
        } else {
            VersionsSkeletonList()
        }
    }
}

private struct VersionsSkeletonList: View {
    var body: some View {
        ScrollView {
            LazyVStack(spacing: EnglobedDesign.space16) {
                ForEach(0..<4, id: \.self) { _ in
                    EnglobedSkeletonView(style: .row)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, EnglobedDesign.space40)
            .padding(.vertical, EnglobedDesign.space24)
        }
    }
}
