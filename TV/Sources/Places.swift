import EnglobeDCore
import StremioKit
import SwiftUI

// Activity (historique groupé par jour) + helpers de date partagés.

/// "Today", "Tomorrow", "Yesterday", or the weekday and date.
private func dayName(_ date: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return L("Today") }
    if calendar.isDateInTomorrow(date) { return L("Tomorrow") }
    if calendar.isDateInYesterday(date) { return L("Yesterday") }
    return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))
}

private let isoParser: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
}()

private let isoPlain = ISO8601DateFormatter()

/// Parse une date ISO-8601 (fractionnaires variables).
func parseDate(_ text: String?) -> Date? {
    guard let text else { return nil }
    if let date = isoParser.date(from: text) ?? isoPlain.date(from: text) { return date }
    let trimmed = text.replacingOccurrences(of: #"\.(\d{3})\d*"#, with: ".$1", options: .regularExpression)
    return isoParser.date(from: trimmed)
}

/// A day's heading and its row of stills.
private struct DayRow: View {
    let title: String
    let detail: String?
    let items: [Item]
    var upcoming = false
    var rowId: String? = nil
    let play: (Item) -> Void
    @Namespace private var rowScope
    @State private var restoredId: String?
    @State private var lastFocusedIndex = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.px(10)) {
                Text(title).font(EnglobedDesign.font(.headline, .semibold))
                if let detail { Text(detail).font(EnglobedDesign.font(.callout)).foregroundStyle(Theme.gray400) }
            }
            .pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: EnglobedDesign.space24) {
                    ForEach(items) { item in
                        WideCard(item: item, upcoming: upcoming, onFocused: {
                            guard let rowId else { return }
                            RailFocusMemory.note(rowId: rowId, itemId: item.id)
                            if let index = items.firstIndex(where: { $0.id == item.id }) {
                                lastFocusedIndex = index
                            }
                        }) { play(item) }
                        .prefersDefaultFocus(rowId != nil && item.id == restoredId, in: rowScope)
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .scrollClipDisabled()
            .edgeToEdge()
        }
        .focusScope(rowScope)
        .focusSection()
        .onAppear { hydrateRailFocus() }
        .onChange(of: items.map(\.id)) { _, _ in hydrateRailFocus() }
    }

    private func hydrateRailFocus() {
        // Écrit les notes en attente avant de relire le focus mémorisé.
        RailFocusMemory.flush()
        guard let rowId else {
            restoredId = items.first?.id
            return
        }
        let map = Preferences.stringDictionary(.shellRailFocus)
        let remembered = ShellStateRestore.railFocus(in: map, rowId: rowId)
        if let remembered, let index = items.firstIndex(where: { $0.id == remembered }) {
            restoredId = items[index].id
            lastFocusedIndex = index
        } else if !items.isEmpty {
            // La carte d'origine a disparu : focus sur sa voisine à la même position,
            // jamais en haut sans raison.
            restoredId = items[min(lastFocusedIndex, items.count - 1)].id
        } else {
            restoredId = nil
        }
    }
}

// MARK: - Activity

struct ActivityView: View {
    @Environment(Session.self) private var session
    @Environment(\.openRoute) private var openRoute
    let model: YouActivityModel
    @State private var choice: VersionChoice?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.sectionSpacing) {
                if model.loadFailed && model.days.isEmpty {
                    EnglobedMessageStateView(
                        kind: .error,
                        message: L("Something went wrong."),
                        actionTitle: L("Try again"),
                        onAction: { Task { await model.load(session: session) } }
                    )
                } else if !model.loaded && model.days.isEmpty {
                    SkeletonRow(
                        title: nil,
                        wide: true,
                        cardWidth: HomeCompactLayout.wideCardWidth,
                        usesShelfPadding: true
                    )
                    SkeletonRow(
                        title: nil,
                        wide: true,
                        cardWidth: HomeCompactLayout.wideCardWidth,
                        usesShelfPadding: true
                    )
                } else if model.loaded && model.days.isEmpty {
                    EnglobedMessageStateView(
                        kind: .empty,
                        message: L("What you watch shows here."),
                        actionTitle: L("Try again"),
                        onAction: { Task { await model.load(session: session) } }
                    )
                }
                ForEach(model.days) { group in
                    DayRow(
                        title: group.day.map(dayName) ?? L("Earlier"),
                        detail: nil,
                        items: group.items,
                        rowId: "you.activity.\(group.id)"
                    ) { item in
                        Task {
                            if let next = await playChoice(for: item, session: session) {
                                choice = next
                            } else if item.isSeries {
                                openRoute(.item(item))
                            } else if item.isEpisode, let seriesId = item.seriesId {
                                var series = Item(id: seriesId, name: item.seriesName ?? item.name, type: "Series")
                                series.aiostreams = ItemExtension(sharedId: seriesId)
                                openRoute(.item(series))
                            } else {
                                openRoute(.item(item))
                            }
                        }
                    }
                }
            }
            .padding(.bottom, Theme.px(64))
        }
        .edgeToEdge()
        .task(id: "activity-load") { if !model.loaded { await model.load(session: session) } }
        .refreshOnReturn { await model.load(session: session) }
        .reloadOnWatchChange { await model.load(session: session) }
        .playFlow($choice)
    }
}
