import StremioKit
import SwiftUI

// Calendar and Activity, from the web app's pages/calendar.tsx and pages/history.tsx: what
// airs in the coming days, and what was watched, each grouped by day.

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
    let play: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.px(10)) {
                Text(title).font(Theme.font(Theme.lg, .semibold))
                if let detail { Text(detail).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400) }
            }
            .pagePadding()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(items) { item in
                        WideCard(item: item, upcoming: upcoming) { play(item) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
        }
        .focusSection()
    }
}

// MARK: - Calendar

struct CalendarView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.openRoute) private var openRoute
    @State private var month = Calendar.current.date(
        from: Calendar.current.dateComponents([.year, .month], from: Date())
    ) ?? Date()
    @State private var days: [(Date, [Item])] = []
    @State private var loaded = false
    @State private var choice: VersionChoice?
    @State private var scrollToken = 0

    private var calendar: Calendar { Calendar.current }

    private var isCurrentMonth: Bool {
        calendar.isDate(month, equalTo: Date(), toGranularity: .month)
    }

    private var monthLabel: String {
        month.formatted(.dateTime.month(.wide).year().locale(AppLanguage.locale))
    }

    private var monthBounds: (from: Date, until: Date) {
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
        // Un jour de chaque côté, comme le web (dates à minuit UTC).
        let from = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let until = calendar.date(byAdding: .day, value: 1, to: end) ?? end
        return (from, until)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.px(32)) {
                    PageTitle(text: L("Calendar"))
                    monthBar
                    if loaded && days.isEmpty {
                        Text(L("Nothing airs this month from your shows or watchlist."))
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(Theme.gray400)
                            .pagePadding()
                            .focusable()
                    }
                    if !loaded { ProgressView().frame(maxWidth: .infinity) }
                    ForEach(days.indices, id: \.self) { index in
                        let day = days[index].0
                        let items = days[index].1
                        DayRow(
                            title: dayName(day),
                            detail: L("%ld titles", items.count),
                            items: items,
                            upcoming: true
                        ) { item in
                            openOrPlay(item)
                        }
                        .id(dayKey(day))
                    }
                }
                .padding(.bottom, Theme.px(64))
            }
            .edgeToEdge()
            .onChange(of: scrollToken) { _, _ in
                guard isCurrentMonth, loaded else { return }
                let today = calendar.startOfDay(for: Date())
                let target = days.first(where: { $0.0 >= today })?.0 ?? days.last?.0
                guard let target else { return }
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(dayKey(target), anchor: .top)
                    }
                }
            }
        }
        .task(id: monthKey(month)) { await load() }
        .playFlow($choice)
    }

    private var monthBar: some View {
        HStack(spacing: Theme.px(12)) {
            Button {
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(CircleIconStyle())
            .accessibilityLabel(L("Previous month"))

            Text(monthLabel)
                .font(Theme.font(Theme.lg, .semibold))
                .frame(minWidth: Theme.px(200), alignment: .center)

            Button {
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(CircleIconStyle())
            .accessibilityLabel(L("Next month"))

            if !isCurrentMonth {
                Button(L("Today")) {
                    month = calendar.date(
                        from: calendar.dateComponents([.year, .month], from: Date())
                    ) ?? Date()
                }
                .buttonStyle(SoftPillStyle())
            }
        }
        .pagePadding()
        .focusSection()
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: month) {
            month = calendar.date(from: calendar.dateComponents([.year, .month], from: next)) ?? next
        }
    }

    private func openOrPlay(_ item: Item) {
        let aired = parseDate(item.premiereDate).map { $0 <= Date() } ?? true
        if aired, item.playable, item.locationType != "Virtual" {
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
        } else if item.isEpisode, let seriesId = item.seriesId {
            var series = Item(id: seriesId, name: item.seriesName ?? item.name, type: "Series")
            series.aiostreams = ItemExtension(sharedId: seriesId)
            openRoute(.item(series))
        } else {
            openRoute(.item(item))
        }
    }

    private func load() async {
        loaded = false
        days = []
        let bounds = monthBounds
        let items = await StremioLibraryBridge.airingItems(
            from: bounds.from,
            until: bounds.until,
            session: session
        )
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        var grouped: [Date: [Item]] = [:]
        for item in items {
            guard let date = parseDate(item.premiereDate) ?? dayOnlyDate(item.premiereDate) else { continue }
            let day = calendar.startOfDay(for: date)
            guard day >= monthStart, day < monthEnd else { continue }
            grouped[day, default: []].append(item)
        }
        days = grouped.keys.sorted().map { day in
            let sorted = (grouped[day] ?? []).sorted {
                (parseDate($0.premiereDate) ?? .distantPast) < (parseDate($1.premiereDate) ?? .distantPast)
            }
            return (day, sorted)
        }
        loaded = true
        if isCurrentMonth { scrollToken += 1 }
    }

    private func monthKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)"
    }

    private func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    private func dayOnlyDate(_ text: String?) -> Date? {
        guard let text else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.date(from: String(text.prefix(10)))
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
    @EnvironmentObject private var session: Session
    @Environment(\.openRoute) private var openRoute
    @State private var entries: [HistoryEntry] = []
    @State private var loaded = false
    @State private var loading = false
    @State private var choice: VersionChoice?

    /// Days in order; within a day, one card a show, its latest episode.
    private var days: [(Date?, [Item])] {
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
        return order.map { ($0, byDay[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(32)) {
                PageTitle(text: L("Activity"))
                if loaded && entries.isEmpty {
                    Text(L("What you watch shows here."))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                        .focusable()
                }
                if !loaded { ProgressView().frame(maxWidth: .infinity) }
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    DayRow(title: day.0.map(dayName) ?? L("Earlier"), detail: nil, items: day.1) { item in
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
                    .onAppear { if index == days.count - 1 { Task { await more() } } }
                }
                if loading && loaded { ProgressView().frame(maxWidth: .infinity) }
            }
            .padding(.bottom, Theme.px(64))
        }
        .edgeToEdge()
        .task { if !loaded { await more() } }
        .refreshOnReturn {
            entries = []
            loaded = false
            await more()
        }
        .reloadOnWatchChange {
            entries = []
            loaded = false
            await more()
        }
        .playFlow($choice)
    }

    private func more() async {
        _ = try? await session.services.library.pull(force: false)
        let rows = session.services.library.libraryBoard()
            .filter {
                $0.state.lastWatched != nil || $0.state.timeOffset > 0 || $0.state.isWatched
            }
            .sorted {
                ($0.state.lastWatched?.date ?? $0._mtime.date)
                    > ($1.state.lastWatched?.date ?? $1._mtime.date)
            }
        let listed = await StremioLibraryBridge.enrichBoard(rows, session: session)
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
        loaded = true
    }
}
