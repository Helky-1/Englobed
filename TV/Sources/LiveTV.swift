import IPTVKit
import SwiftUI
import TwitchKit

/// Source affichée dans Live TV : IPTV ou Twitch.
enum LiveTVSource: String {
    case iptv
    case twitch

    static var current: LiveTVSource {
        LiveTVSource(rawValue: UserDefaults.standard.string(forKey: "live.source") ?? "") ?? .iptv
    }

    static func set(_ source: LiveTVSource) {
        UserDefaults.standard.set(source.rawValue, forKey: "live.source")
    }
}

/// Chaînes récemment jouées sur cet Apple TV.
enum RecentChannels {
    private static let key = "live.recent"
    private static let limit = 30

    static var ids: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func note(_ id: String) {
        UserDefaults.standard.set(Array(([id] + ids.filter { $0 != id }).prefix(limit)), forKey: key)
    }
}

/// Logo de chaîne (URL absolue), sinon numéro ou initiales.
struct ChannelLogo: View {
    @EnvironmentObject private var session: Session
    let channel: Item

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous).fill(Theme.gray800)
            if let url = logoURL {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFit().padding(Theme.px(6))
                    } else if case .failure = phase {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
    }

    private var logoURL: URL? {
        ArtURL.poster(channel, client: session.client, height: 180)
    }

    private var fallback: some View {
        Text(channel.channelNumber ?? String((channel.name ?? "?").prefix(2)))
            .font(Theme.font(Theme.base, .semibold))
            .foregroundStyle(Theme.gray300)
    }
}

// Live TV IPTV (Xtream / M3U) : liste now/next ou guide ~6 h. Sélection confirmée uniquement.

struct LiveTVView: View {
    @EnvironmentObject private var prefs: Preferences
    @ObservedObject private var iptv = IPTVStore.shared
    @Environment(\.scenePhase) private var scenePhase

    @State private var source: LiveTVSource = .current
    @State private var group = UserDefaults.standard.string(forKey: "live.group") ?? IPTVCatalogService.allCategoryId
    @State private var guide = UserDefaults.standard.string(forKey: "live.view") == "guide"
    @State private var now = Date()
    @State private var choice: VersionChoice?
    @State private var epgBusy = false

    private var categories: [IPTVCategory] {
        var list: [IPTVCategory] = [
            IPTVCategory(id: IPTVCatalogService.allCategoryId, name: L("All channels")),
        ]
        if !RecentChannels.ids.isEmpty {
            list.append(IPTVCategory(id: IPTVCatalogService.recentCategoryId, name: L("Recent")))
        }
        list.append(contentsOf: iptv.snapshot?.categories ?? [])
        return list
    }

    private var channels: [IPTVChannel] {
        iptv.orderedChannels(categoryId: group)
    }

    private var items: [Item] {
        channels.map { channel in
            let pair = iptv.snapshot?.nowAndNext(for: channel.id, at: now)
            return channel.asItem(now: pair?.now)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                PageTitle(text: L("Live TV"))
                sourcePicker
                if source == .twitch {
                    TwitchLiveView()
                } else {
                    iptvContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .edgeToEdge()
        .playFlow($choice)
        .task { await TwitchService.shared.bootstrap() }
        .task { if source == .iptv { await iptv.reload() } }
        .task(id: group) {
            guard source == .iptv else { return }
            UserDefaults.standard.set(group, forKey: "live.group")
            await loadEPGForVisible()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                now = Date()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, source == .iptv else { return }
            Task { await iptv.refreshEPG(foregroundResume: true) }
        }
        .onChange(of: guide) { _, value in
            UserDefaults.standard.set(value ? "guide" : "list", forKey: "live.view")
        }
        .onChange(of: source) { _, value in
            LiveTVSource.set(value)
            if value == .iptv { Task { await iptv.reload() } }
        }
    }

    private var sourcePicker: some View {
        HStack(spacing: Theme.px(12)) {
            Button(L("IPTV")) { source = .iptv }
                .buttonStyle(SoftPillStyle(selected: source == .iptv))
            Button("Twitch") { source = .twitch }
                .buttonStyle(SoftPillStyle(selected: source == .twitch))
            Spacer()
        }
        .pagePadding()
        .focusSection()
    }

    @ViewBuilder
    private var iptvContent: some View {
        if !iptv.configured {
            Text(L("L’IPTV (Xtream / M3U) : configurez le compte dans Réglages → Compte."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .frame(maxWidth: Theme.px(560), alignment: .leading)
                .pagePadding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .focusable()
        } else if guide && !items.isEmpty {
            VStack(alignment: .leading, spacing: Theme.px(20)) {
                controls
                GuideView(
                    channels: items,
                    schedules: schedules,
                    window: guideWindow,
                    now: now,
                    play: play
                )
            }
            .padding(.bottom, Theme.px(24))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            listPage
        }
    }

    private var listPage: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(20)) {
                controls
                if iptv.loading && items.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, Theme.px(40))
                } else if let error = iptv.error, items.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.px(12)) {
                        ErrorText(text: error)
                        Button(L("Try again")) { Task { await iptv.reload(force: true) } }
                            .buttonStyle(SoftPillStyle())
                    }
                    .pagePadding()
                } else if items.isEmpty {
                    Text(L("No channels in this group."))
                        .foregroundStyle(Theme.gray400)
                        .pagePadding()
                } else {
                    LazyVStack(spacing: Theme.px(8)) {
                        ForEach(items) { channel in
                            ChannelNowRow(
                                channel: channel,
                                nextTitle: nextTitle(for: channel.id),
                                now: now
                            ) {
                                play(channel)
                            }
                        }
                    }
                    .pagePadding()
                }
            }
            .padding(.bottom, Theme.px(48))
        }
    }

    private var controls: some View {
        HStack(spacing: Theme.px(12)) {
            Menu {
                ForEach(categories) { category in
                    Button(category.name) { group = category.id }
                }
            } label: {
                Label(categories.first { $0.id == group }?.name ?? L("All channels"), systemImage: "line.3.horizontal.decrease.circle")
            }
            .buttonStyle(SoftPillStyle())

            Button {
                guide.toggle()
            } label: {
                Label(guide ? L("List") : L("Guide"), systemImage: guide ? "list.bullet" : "calendar")
            }
            .buttonStyle(SoftPillStyle(selected: guide))

            Button {
                Task {
                    await iptv.reload(force: true)
                    await iptv.refreshEPG(force: true)
                    await loadEPGForVisible()
                }
            } label: {
                Label(L("Refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SoftPillStyle())
            .disabled(iptv.loading || epgBusy)

            if epgBusy {
                ProgressView()
            }
            Spacer()
        }
        .pagePadding()
        .focusSection()
    }

    private var schedules: [String: [Item]] {
        guard let snapshot = iptv.snapshot else { return [:] }
        var map: [String: [Item]] = [:]
        for channel in channels {
            let entries = snapshot.epgByChannel[channel.id] ?? []
            map[channel.id] = entries.map { entry in
                var programme = Item(id: entry.id, name: entry.title, type: "Program")
                programme.channelId = channel.id
                programme.channelName = channel.name
                programme.startDate = ISO8601DateFormatter().string(from: entry.start)
                programme.endDate = ISO8601DateFormatter().string(from: entry.end)
                programme.overview = entry.summary
                return programme
            }
        }
        return map
    }

    private var guideWindow: (start: Date, end: Date) {
        let calendar = Calendar.current
        let minute = calendar.component(.minute, from: now)
        let start = calendar.date(byAdding: .minute, value: -(minute % 30) - 30, to: now) ?? now
        let end = calendar.date(byAdding: .hour, value: 6, to: start) ?? start.addingTimeInterval(6 * 3600)
        return (start, end)
    }

    private func nextTitle(for channelId: String) -> String? {
        iptv.snapshot?.nowAndNext(for: channelId, at: now).next?.title
    }

    private func play(_ channel: Item) {
        RecentChannels.note(channel.id)
        choice = VersionChoice(item: channel, startMs: nil, mode: .straight)
    }

    private func loadEPGForVisible() async {
        let ids = Array(channels.prefix(40).map(\.id))
        guard !ids.isEmpty else { return }
        epgBusy = true
        defer { epgBusy = false }
        if iptv.snapshot?.kind == .xtream {
            await iptv.prefetchEPG(for: ids)
        } else {
            await iptv.refreshEPG(force: false)
        }
    }
}

struct ChannelNowRow: View {
    let channel: Item
    let nextTitle: String?
    let now: Date
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            HStack(spacing: Theme.px(16)) {
                ChannelLogo(channel: channel)
                    .frame(width: Theme.px(120), height: Theme.px(68))
                VStack(alignment: .leading, spacing: Theme.px(4)) {
                    Text(channel.name ?? "")
                        .font(Theme.font(Theme.base, .semibold))
                        .lineLimit(1)
                    Text(channel.currentProgram?.name ?? L("Live"))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(1)
                    if let nextTitle {
                        Text(L("Next: %@", nextTitle))
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.gray500)
                            .lineLimit(1)
                    }
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.15))
                            Capsule().fill(Theme.brand500)
                                .frame(
                                    width: geometry.size.width * airedShare(
                                        from: channel.currentProgram?.starts,
                                        to: channel.currentProgram?.ends,
                                        now: now
                                    )
                                )
                        }
                    }
                    .frame(height: Theme.px(4))
                    .padding(.top, Theme.px(4))
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, Theme.px(8))
            .padding(.horizontal, Theme.px(12))
            .background(
                RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                    .fill(Theme.gray900.opacity(0.55))
            )
        }
        .buttonStyle(CardStyle())
    }
}

/// Guide des prochaines heures : une rangée par chaîne, cellules = programmes.
struct GuideView: View {
    let channels: [Item]
    let schedules: [String: [Item]]
    let window: (start: Date, end: Date)
    let now: Date
    let play: (Item) -> Void

    private let rowHeight = Theme.px(72)
    private let labelWidth = Theme.px(200)
    private var hourWidth: CGFloat { Theme.px(220) }

    private var totalWidth: CGFloat {
        let hours = window.end.timeIntervalSince(window.start) / 3600
        return hourWidth * CGFloat(max(hours, 1))
    }

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 0) {
                timelineHeader
                ForEach(channels) { channel in
                    HStack(alignment: .top, spacing: 0) {
                        Button { play(channel) } label: {
                            HStack(spacing: Theme.px(10)) {
                                ChannelLogo(channel: channel)
                                    .frame(width: Theme.px(72), height: Theme.px(40))
                                Text(channel.name ?? "")
                                    .font(Theme.font(Theme.sm, .semibold))
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(width: labelWidth, height: rowHeight, alignment: .leading)
                            .padding(.trailing, Theme.px(8))
                        }
                        .buttonStyle(CardStyle())

                        ZStack(alignment: .leading) {
                            guideLane(for: channel)
                            nowLine
                        }
                        .frame(width: totalWidth, height: rowHeight)
                    }
                }
            }
            .pagePadding()
            .padding(.bottom, Theme.px(40))
        }
    }

    private var timelineHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: labelWidth, height: Theme.px(28))
            HStack(spacing: 0) {
                ForEach(hourTicks, id: \.self) { tick in
                    Text(Self.timeLabel.string(from: tick))
                        .font(Theme.font(13, .medium))
                        .foregroundStyle(Theme.gray400)
                        .frame(width: hourWidth, alignment: .leading)
                }
            }
            .frame(width: totalWidth, alignment: .leading)
        }
        .padding(.bottom, Theme.px(8))
    }

    private var hourTicks: [Date] {
        var ticks: [Date] = []
        var cursor = window.start
        while cursor < window.end {
            ticks.append(cursor)
            cursor = cursor.addingTimeInterval(3600)
        }
        return ticks
    }

    private var nowLine: some View {
        let x = xOffset(for: now)
        return Rectangle()
            .fill(Color.red.opacity(0.85))
            .frame(width: 2, height: rowHeight)
            .offset(x: x)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func guideLane(for channel: Item) -> some View {
        let programmes = (schedules[channel.id] ?? []).filter { programme in
            guard let start = programme.starts, let end = programme.ends else { return false }
            return end > window.start && start < window.end
        }
        ZStack(alignment: .leading) {
            Rectangle().fill(Theme.gray900.opacity(0.35))
            ForEach(programmes) { programme in
                let start = max(programme.starts ?? window.start, window.start)
                let end = min(programme.ends ?? window.end, window.end)
                let x = xOffset(for: start)
                let width = max(Theme.px(48), CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - Theme.px(4))
                Button { play(channel) } label: {
                    Text(programme.name ?? "")
                        .font(Theme.font(13, .medium))
                        .lineLimit(2)
                        .padding(.horizontal, Theme.px(8))
                        .frame(width: width, height: rowHeight - Theme.px(8), alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.px(6), style: .continuous)
                                .fill(Theme.gray800)
                        )
                }
                .buttonStyle(CardStyle())
                .offset(x: x)
            }
        }
        .clipped()
    }

    private func xOffset(for date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(window.start) / 3600
        return CGFloat(hours) * hourWidth
    }

    private static let timeLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
