import EnglobeDCore
import StremioKit
import SwiftUI

// Calendar (grille mensuelle) et Activity (historique groupé par jour).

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
    @ObservedObject private var reachability = NetworkReachability.shared
    @State private var month = Calendar.current.date(
        from: Calendar.current.dateComponents([.year, .month], from: Date())
    ) ?? Date()
    @State private var byDay: [Date: [Item]] = [:]
    @State private var loaded = false
    @State private var loading = false
    @State private var loadError: String?
    @State private var choice: VersionChoice?
    @State private var selectedDay: Date?
    @FocusState private var focusedDay: Date?
    @Namespace private var calendarScope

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

    /// En-têtes de semaine, alignés sur `firstWeekday` du calendrier.
    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Toujours 6 semaines × 7 jours pour un layout stable sans scroll.
    private var gridDays: [Date] {
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let weekday = calendar.component(.weekday, from: monthStart)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -lead, to: monthStart) ?? monthStart
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: gridStart) }
    }

    private var selectedItems: [Item] {
        guard let selectedDay else { return [] }
        return byDay[calendar.startOfDay(for: selectedDay)] ?? []
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                header
                let phase = ScreenContentState.phase(
                    isOffline: !reachability.isOnline,
                    hasContent: !byDay.isEmpty || (loaded && loadError == nil),
                    isLoading: loading && byDay.isEmpty,
                    error: loadError
                )
                if phase == .loading {
                    ContentSkeletonGrid(count: 6, style: .wide)
                } else if phase == .error || phase == .offline || (loaded && byDay.isEmpty) {
                    ContentStateView(
                        phase: byDay.isEmpty && loaded && loadError == nil && reachability.isOnline ? .empty : phase,
                        errorMessage: loadError,
                        emptyMessage: L("Nothing airs this month from your shows or watchlist."),
                        onRetry: { Task { await load() } }
                    ) { EmptyView() }
                } else {
                    weekdayHeader
                    monthGrid
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(selectedDay == nil ? 1 : 0.35)
                        .allowsHitTesting(selectedDay == nil)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.bottom, Theme.px(24))

            if let selectedDay {
                dayPanel(for: selectedDay)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.ease(Motion.base), value: selectedDay.map(dayKey))
        .focusScope(calendarScope)
        .task(id: monthKey(month)) { await load() }
        .playFlow($choice)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.px(16)) {
            Text(L("Calendar"))
                .font(Theme.font(Theme.xl3, .bold))
            Spacer(minLength: Theme.px(16))
            monthBar
        }
        .pagePadding()
        .padding(.top, Theme.px(40))
        .focusSection()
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
                    goToToday()
                }
                .buttonStyle(SoftPillStyle())
            }
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: Theme.px(8)) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol.uppercased(with: AppLanguage.locale))
                    .font(Theme.font(Theme.xs, .semibold))
                    .foregroundStyle(Theme.gray400)
                    .frame(maxWidth: .infinity)
            }
        }
        .pagePadding()
    }

    private var monthGrid: some View {
        GeometryReader { geo in
            let gap = Theme.px(8)
            let cols = 7
            let rows = 6
            let cellW = (geo.size.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
            let cellH = (geo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            let days = gridDays

            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<cols, id: \.self) { col in
                            let date = days[row * cols + col]
                            let inMonth = calendar.isDate(date, equalTo: month, toGranularity: .month)
                            CalendarDayCell(
                                date: date,
                                items: inMonth ? (byDay[calendar.startOfDay(for: date)] ?? []) : [],
                                inMonth: inMonth,
                                isToday: calendar.isDateInToday(date)
                            ) {
                                selectDay(date)
                            }
                            .focused($focusedDay, equals: date)
                            .frame(width: cellW, height: cellH)
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .pagePadding()
        .focusSection()
    }

    private func dayPanel(for day: Date) -> some View {
        let items = selectedItems
        return VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.px(12)) {
                Text(dayName(day))
                    .font(Theme.font(Theme.lg, .semibold))
                Text(L("%ld titles", items.count))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray400)
                Spacer()
                Button(L("Fermer")) { selectedDay = nil }
                    .buttonStyle(SoftPillStyle())
            }
            .pagePadding()

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(items) { item in
                        WideCard(
                            item: item,
                            upcoming: true,
                            seriesArtwork: item.isSeries && (item.childCount ?? 0) > 1
                        ) { openOrPlay(item) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
                .padding(.bottom, Theme.px(24))
            }
            .edgeToEdge()
        }
        .padding(.top, Theme.px(20))
        .background(
            LinearGradient(
                colors: [Theme.background.opacity(0), Theme.background, Theme.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
        .focusSection()
        .onExitCommand { selectedDay = nil }
    }

    private func selectDay(_ date: Date) {
        guard calendar.isDate(date, equalTo: month, toGranularity: .month) else { return }
        let day = calendar.startOfDay(for: date)
        guard byDay[day]?.isEmpty == false else { return }
        selectedDay = day
    }

    private func shiftMonth(_ delta: Int) {
        selectedDay = nil
        if let next = calendar.date(byAdding: .month, value: delta, to: month) {
            month = calendar.date(from: calendar.dateComponents([.year, .month], from: next)) ?? next
        }
    }

    private func goToToday() {
        selectedDay = nil
        month = calendar.date(
            from: calendar.dateComponents([.year, .month], from: Date())
        ) ?? Date()
        focusedDay = calendar.startOfDay(for: Date())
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
        let monthToken = monthKey(month)
        selectedDay = nil
        // Nouveau mois (task id) : squelettes OK. Un refresh du même mois garderait byDay — ici l’id change à chaque mois.
        byDay = [:]
        loading = true
        loaded = false
        loadError = nil
        let bounds = monthBounds
        let items = await StremioLibraryBridge.airingItems(
            from: bounds.from,
            until: bounds.until,
            session: session
        )
        guard !Task.isCancelled, monthKey(month) == monthToken else {
            if monthKey(month) == monthToken { loading = false }
            return
        }
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        var grouped: [Date: [Item]] = [:]
        for item in items {
            guard let date = parseDate(item.premiereDate) ?? dayOnlyDate(item.premiereDate) else { continue }
            let day = calendar.startOfDay(for: date)
            guard day >= monthStart, day < monthEnd else { continue }
            grouped[day, default: []].append(item)
        }
        // Totaux du mois par série : pour détecter un drop complet (tout le mois le même jour).
        var monthEpisodesBySeries: [String: Int] = [:]
        for dayItems in grouped.values {
            for item in dayItems where item.isEpisode {
                monthEpisodesBySeries[seriesKey(for: item), default: 0] += 1
            }
        }
        for key in grouped.keys {
            let collapsed = collapseSeriesDrops(
                grouped[key] ?? [],
                monthEpisodeCount: monthEpisodesBySeries
            )
            grouped[key] = collapsed.sorted {
                (parseDate($0.premiereDate) ?? .distantPast) < (parseDate($1.premiereDate) ?? .distantPast)
            }
        }
        byDay = grouped
        loaded = true
        loading = false
        if grouped.isEmpty && !reachability.isOnline {
            loadError = L("You're offline. Check the network and try again.")
        }
        if isCurrentMonth {
            focusedDay = calendar.startOfDay(for: Date())
        } else if let first = grouped.keys.sorted().first {
            focusedDay = first
        }
    }

    /// Id série stable pour regrouper les épisodes d’un drop.
    private func seriesKey(for item: Item) -> String {
        if let seriesId = item.seriesId, !seriesId.isEmpty { return seriesId }
        return StremioMeta.seriesID(fromEpisodeID: item.id)
    }

    /// Regroupe les épisodes d’une même série sortis le même jour (drop complet / binge).
    private func collapseSeriesDrops(
        _ items: [Item],
        monthEpisodeCount: [String: Int]
    ) -> [Item] {
        var bySeries: [String: [Item]] = [:]
        for item in items where item.isEpisode {
            bySeries[seriesKey(for: item), default: []].append(item)
        }

        var seen = Set<String>()
        var result: [Item] = []
        result.reserveCapacity(items.count)
        for item in items {
            guard item.isEpisode else {
                result.append(item)
                continue
            }
            let key = seriesKey(for: item)
            let dayEps = bySeries[key] ?? [item]
            if shouldCollapseDrop(dayEps, monthTotal: monthEpisodeCount[key] ?? dayEps.count) {
                if seen.insert(key).inserted {
                    result.append(seriesDropItem(from: dayEps))
                }
            } else {
                result.append(item)
            }
        }
        return result
    }

    /// Drop si ≥ 3 épisodes le même jour, ou si toute la série du mois sort ce jour-là (≥ 2).
    private func shouldCollapseDrop(_ dayEpisodes: [Item], monthTotal: Int) -> Bool {
        guard dayEpisodes.count >= 2 else { return false }
        if dayEpisodes.count >= 3 { return true }
        return monthTotal == dayEpisodes.count
    }

    private func seriesDropItem(from episodes: [Item]) -> Item {
        let first = episodes[0]
        let key = seriesKey(for: first)
        var item = Item(id: key, name: first.seriesName ?? first.name, type: "Series")
        item.seriesId = key
        item.childCount = episodes.count
        item.aiostreams = ItemExtension(sharedId: key)
        item.backdropImageTags = first.parentBackdropImageTags ?? first.backdropImageTags
        item.parentBackdropImageTags = first.parentBackdropImageTags
        let library = session.services.library.item(
            matching: [key, first.seriesId].compactMap { $0 },
            nameHint: first.seriesName ?? first.name
        )
        if let poster = library?.poster, !poster.isEmpty {
            item.imageTags = ["primary": poster]
        } else if let primary = first.tag("Primary") {
            item.imageTags = ["primary": primary]
        }
        let earliest = episodes
            .compactMap { parseDate($0.premiereDate) ?? dayOnlyDate($0.premiereDate) }
            .min()
        if let earliest {
            item.premiereDate = StremioISO8601.string(from: earliest)
        } else {
            item.premiereDate = first.premiereDate
        }
        return item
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

/// Une case du mois : numéro du jour + miniatures des sorties.
private struct CalendarDayCell: View {
    let date: Date
    let items: [Item]
    let inMonth: Bool
    let isToday: Bool
    let action: () -> Void

    private var dayNumber: String {
        String(Calendar.current.component(.day, from: date))
    }

    private var previewItems: [Item] { Array(items.prefix(3)) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                HStack(alignment: .center, spacing: Theme.px(6)) {
                    Text(dayNumber)
                        .font(Theme.font(isToday ? Theme.base : Theme.sm, isToday ? .bold : .semibold))
                        .foregroundStyle(isToday ? Color.white : dayNumberColor)
                        .frame(width: Theme.px(28), height: Theme.px(28))
                        .background {
                            if isToday {
                                Circle().fill(Theme.brand500)
                            }
                        }
                    Spacer(minLength: 0)
                    if !items.isEmpty {
                        Text("\(items.count)")
                            .font(Theme.font(Theme.xs, .semibold))
                            .foregroundStyle(Theme.gray300)
                            .padding(.horizontal, Theme.px(6))
                            .padding(.vertical, Theme.px(2))
                            .background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                }

                if !previewItems.isEmpty {
                    HStack(spacing: Theme.px(4)) {
                        ForEach(previewItems) { item in
                            RemoteImage(url: ArtURL.still(item, height: 120) ?? ArtURL.poster(item, height: 120))
                                .frame(maxWidth: .infinity)
                                .aspectRatio(16 / 9, contentMode: .fill)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous))
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(Theme.px(8))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                    .fill(cellFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                    .stroke(cellStroke, lineWidth: Theme.px(1))
            )
            .opacity(inMonth ? 1 : 0.4)
        }
        .buttonStyle(CardStyle(radius: Theme.px(10)))
        .disabled(!inMonth)
    }

    private var dayNumberColor: Color {
        inMonth ? Theme.gray200 : Theme.gray500
    }

    private var cellFill: Color {
        if !inMonth { return Theme.gray900.opacity(0.35) }
        if !items.isEmpty { return Color.white.opacity(0.06) }
        return Theme.gray900
    }

    private var cellStroke: Color {
        if isToday { return Theme.brand500.opacity(0.55) }
        return Color.white.opacity(inMonth ? 0.06 : 0.03)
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
