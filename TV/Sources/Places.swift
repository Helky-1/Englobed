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

/// Groupe Activity par jour — id stable (pas l’offset dans la liste).
private struct ActivityDayGroup: Identifiable {
    let id: String
    let day: Date?
    let items: [Item]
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
        guard let rowId else {
            restoredId = items.first?.id
            return
        }
        let map = Preferences.stringDictionary(.shellRailFocus)
        let id = ShellStateRestore.railFocus(in: map, rowId: rowId)
        if let id, items.contains(where: { $0.id == id }) {
            restoredId = id
        } else {
            restoredId = items.first?.id
        }
    }
}

// MARK: - Activity

struct HistoryEntry: Decodable {
    var kind: String?
    var played: Bool?
    var positionMs: Double?
    var durationMs: Double?
    var lastPlayedAt: Double?
    var sortAt: Double?
    var item: Item
}

struct ActivityView: View {
    @Environment(Session.self) private var session
    @Environment(\.openRoute) private var openRoute
    @State private var entries: [HistoryEntry] = []
    @State private var loaded = false
    @State private var loadFailed = false
    @State private var choice: VersionChoice?

    /// Days in order; within a day, one card a show, its latest episode.
    private var days: [ActivityDayGroup] {
        var order: [Date?] = []
        var byDay: [Date?: [Item]] = [:]
        var seen: [Date?: Set<String>] = [:]
        for entry in entries {
            let when = (entry.lastPlayedAt ?? entry.sortAt).map { Date(timeIntervalSince1970: $0 / 1000) }
            let day = when.map { Calendar.current.startOfDay(for: $0) }
            if byDay[day] == nil { order.append(day); byDay[day] = [] }
            let key = entry.item.isEpisode ? (entry.item.seriesId ?? entry.item.id) : entry.item.id
            if seen[day, default: []].insert(key).inserted { byDay[day]?.append(entry.item) }
        }
        return order.map { day in
            ActivityDayGroup(
                id: day.map { String(Int($0.timeIntervalSince1970)) } ?? "earlier",
                day: day,
                items: byDay[day] ?? []
            )
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.sectionSpacing) {
                if loadFailed && entries.isEmpty {
                    EnglobedMessageStateView(
                        kind: .error,
                        message: L("Something went wrong."),
                        actionTitle: L("Try again"),
                        onAction: { Task { await reload() } }
                    )
                } else if !loaded && entries.isEmpty {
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
                } else if loaded && entries.isEmpty {
                    EnglobedMessageStateView(
                        kind: .empty,
                        message: L("What you watch shows here."),
                        actionTitle: L("Try again"),
                        onAction: { Task { await reload() } }
                    )
                }
                ForEach(days) { group in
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
        .task(id: "activity-load") { if !loaded { await more() } }
        .refreshOnReturn { await reload() }
        .reloadOnWatchChange { await reload() }
        .playFlow($choice)
    }

    private func reload() async {
        entries = []
        loaded = false
        loadFailed = false
        await more()
    }

    /// Recharge toute la liste (pas de pagination : la bibliothèque est déjà complète).
    private func more() async {
        var failed = false
        do {
            _ = try await session.services.library.pull(force: false)
        } catch {
            failed = true
        }
        let rows = session.services.library.libraryBoard()
            .filter {
                $0.state.lastWatched != nil || $0.state.timeOffset > 0 || $0.state.isWatched
            }
            .sorted {
                ($0.state.lastWatched?.date ?? $0._mtime.date)
                    > ($1.state.lastWatched?.date ?? $1._mtime.date)
            }
        let listed = await StremioLibraryBridge.enrichBoard(rows, session: session)
        guard !Task.isCancelled else { return }
        let byId = Dictionary(rows.map { ($0._id, $0) }, uniquingKeysWith: { first, _ in first })
        entries = listed.compactMap { item in
            guard let lib = byId[item.id] else { return nil }
            let when = lib.state.lastWatched?.date ?? lib._mtime.date
            let ms = when.timeIntervalSince1970 * 1000
            return HistoryEntry(
                kind: "play",
                played: lib.state.isWatched,
                positionMs: Double(lib.state.timeOffset),
                durationMs: Double(lib.state.duration),
                lastPlayedAt: ms,
                sortAt: ms,
                item: item
            )
        }
        loadFailed = failed && entries.isEmpty
        loaded = true
    }
}
