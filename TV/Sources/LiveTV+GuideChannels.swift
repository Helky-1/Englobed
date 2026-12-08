import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Guide channels / detail

/// Ancien stack SwiftUI — repli / comparaison Instruments. Chemin actif : `GuideUIKitChannelList`.
struct GuideChannelStack: View, Equatable {
    let channelIds: [String]
    let indexById: [String: Int]
    let window: (start: Date, end: Date)
    let prefetchBusy: Bool
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    var onRetryGuide: (() -> Void)? = nil
    let focusBridge: GuideFocusBridge

    private let rowHeight = Theme.px(72)
    private let labelWidth = Theme.px(200)
    private let preferredHourWidth = Theme.px(220)

    @State private var viewportTracker = GuideViewportTracker()

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.channelIds == rhs.channelIds
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
            && lhs.prefetchBusy == rhs.prefetchBusy
    }

    private var windowHours: CGFloat {
        CGFloat(max(window.end.timeIntervalSince(window.start) / 3600, 1))
    }

    var body: some View {
        GeometryReader { geo in
            let hourWidth = hourWidth(for: geo.size.width)
            let totalWidth = hourWidth * windowHours
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(channelIds, id: \.self) { id in
                            GuideChannelRow(
                                channelId: id,
                                window: window,
                                rowHeight: rowHeight,
                                labelWidth: labelWidth,
                                hourWidth: hourWidth,
                                totalWidth: totalWidth,
                                prefetchBusy: prefetchBusy,
                                playId: playId,
                                onOpenProgram: onOpenProgram,
                                onRetryGuide: onRetryGuide,
                                onFocusChannel: { focusBridge.focusChannel(id) },
                                onFocusProgram: { entry in
                                    focusBridge.focusProgram(channelId: id, entry: entry)
                                }
                            )
                            .onAppear {
                                guard let index = indexById[id] else { return }
                                if let report = viewportTracker.note(index, appearing: true) {
                                    onViewport(report.lo, report.hi, report.direction)
                                }
                            }
                            .onDisappear {
                                guard let index = indexById[id] else { return }
                                if let report = viewportTracker.note(index, appearing: false) {
                                    onViewport(report.lo, report.hi, report.direction)
                                }
                            }
                        }
                    } header: {
                        GuideTimelineHeader(
                            window: window,
                            labelWidth: labelWidth,
                            hourWidth: hourWidth,
                            totalWidth: totalWidth
                        )
                        .background(Theme.gray900.opacity(0.96))
                    }
                }
                .padding(.leading, Theme.px(12))
                .padding(.trailing, pageMargin)
                .padding(.bottom, Theme.px(40))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Heure calée sur la largeur réelle du panneau (après shell + rail catégories).
    /// Si la fenêtre (12/24 h) dépasse, on resserre — jamais de `minWidth` qui déborde.
    private func hourWidth(for containerWidth: CGFloat) -> CGFloat {
        let gutter = Theme.px(8)
        let laneBudget = max(
            Theme.px(64),
            containerWidth - Theme.px(12) - pageMargin - labelWidth - gutter
        )
        if preferredHourWidth * windowHours <= laneBudget {
            return preferredHourWidth
        }
        return laneBudget / windowHours
    }
}

/// En-tête horaires (repli SwiftUI `GuideChannelStack`). Chemin actif : `GuideUIKitHeaderReusableView`.
struct GuideTimelineHeader: View {
    let window: (start: Date, end: Date)
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat

    private var tickStepHours: Double {
        window.end.timeIntervalSince(window.start) >= 18 * 3600 ? 2 : 1
    }

    private var tickWidth: CGFloat {
        hourWidth * CGFloat(tickStepHours)
    }

    private var hourTicks: [Date] {
        var ticks: [Date] = []
        var cursor = window.start
        let step = tickStepHours * 3600
        while cursor < window.end {
            ticks.append(cursor)
            cursor = cursor.addingTimeInterval(step)
        }
        return ticks
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let nowInWindow = now >= window.start && now <= window.end
            HStack(spacing: 0) {
                // Coin pane chaînes — aligné sur la colonne labels des rangées.
                Color.clear
                    .frame(width: labelWidth, height: Theme.px(32))
                    .padding(.trailing, Theme.px(8))
                    .background(Theme.gray900.opacity(0.55))
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(hourTicks, id: \.self) { tick in
                            Text(Self.timeLabel.string(from: tick))
                                .font(Theme.font(Theme.xs, .medium))
                                .foregroundStyle(Theme.gray400)
                                .frame(width: tickWidth, alignment: .leading)
                        }
                    }
                    if nowInWindow {
                        nowMarker(at: now)
                    }
                }
                .frame(width: totalWidth, alignment: .leading)
            }
            .padding(.bottom, Theme.px(8))
        }
    }

    private func nowMarker(at now: Date) -> some View {
        let x = CGFloat(now.timeIntervalSince(window.start) / 3600) * hourWidth
        return VStack(spacing: 2) {
            Text(L("Now"))
                .font(Theme.font(Theme.xs, .semibold))
                .foregroundStyle(Color.red)
                .padding(.horizontal, Theme.px(4))
                .background(Color.red.opacity(0.18), in: Capsule())
            Rectangle()
                .fill(Color.red.opacity(0.9))
                .frame(width: 2, height: Theme.px(10))
        }
        .offset(x: max(0, x - Theme.px(18)))
        .allowsHitTesting(false)
    }

    private static let timeLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

/// Signale le focus d’un bouton guide vers le bandeau hero (sans FocusState parent).
struct GuideFocusReporter: ViewModifier {
    @Environment(\.isFocused) private var focused
    let onFocused: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: focused) { _, on in
            if on { onFocused() }
        }
    }
}

/// Rangée guide : EPG via `IPTVEPGSignal` uniquement (pas tout `IPTVStore`).
/// Label OK = lecture ; cellule programme OK = fiche (synopsis) puis Play.
struct GuideChannelRow: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let channelId: String
    let window: (start: Date, end: Date)
    let rowHeight: CGFloat
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat
    var prefetchBusy: Bool = false
    let playId: (String) -> Void
    let onOpenProgram: (GuideProgramSelection) -> Void
    var onRetryGuide: (() -> Void)? = nil
    let onFocusChannel: () -> Void
    let onFocusProgram: (IPTVEPGEntry) -> Void

    var body: some View {
        let _ = epg.revision
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let nowInWindow = now >= window.start && now <= window.end
            HStack(alignment: .top, spacing: 0) {
                channelLabel(at: now)
                    .background(Theme.gray900.opacity(0.55))
                ZStack(alignment: .leading) {
                    guideLane(at: now)
                    if nowInWindow {
                        Rectangle()
                            .fill(Color.red.opacity(0.85))
                            .frame(width: 2, height: rowHeight)
                            .offset(x: xOffset(for: now))
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: totalWidth, height: rowHeight)
            }
        }
    }

    @ViewBuilder
    private func channelLabel(at now: Date) -> some View {
        if let channel = IPTVStore.shared.channel(id: channelId) {
            let pair = IPTVStore.shared.nowAndNext(for: channelId, at: now)
            let item = channel.asItem(now: pair.now)
            Button { playId(channelId) } label: {
                HStack(spacing: Theme.px(10)) {
                    ChannelLogo(
                        channel: item,
                        targetSize: CGSize(width: Theme.px(72), height: Theme.px(40))
                    )
                        .frame(width: Theme.px(72), height: Theme.px(40))
                    VStack(alignment: .leading, spacing: Theme.px(2)) {
                        Text(channel.name)
                            .font(Theme.font(Theme.sm, .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(L("Now: %@", pair.now?.title ?? L("Live")))
                            .font(Theme.font(Theme.xs))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                }
                .frame(width: labelWidth, height: rowHeight, alignment: .leading)
                .padding(.trailing, Theme.px(8))
            }
            .buttonStyle(CardStyle())
            .modifier(GuideFocusReporter(onFocused: onFocusChannel))
        } else {
            Color.clear.frame(width: labelWidth, height: rowHeight)
        }
    }

    @ViewBuilder
    private func guideLane(at now: Date) -> some View {
        let programmes = programmesInWindow
        let state = IPTVStore.shared.epgRowState(
            for: channelId,
            minProgrammes: 1,
            isPrefetching: prefetchBusy,
            now: now
        )
        ZStack(alignment: .leading) {
            Rectangle().fill(Theme.gray900.opacity(0.35))
            if programmes.isEmpty {
                EPGRowStatusView(
                    state: state == .loaded ? .unavailable(.noMatch) : state,
                    onRetry: onRetryGuide
                )
                    .padding(.horizontal, Theme.px(10))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(programmes, id: \.id) { entry in
                    programmeCell(entry, now: now)
                }
            }
        }
        .clipped()
    }

    private var programmesInWindow: [IPTVEPGEntry] {
        IPTVStore.shared.epgEntries(for: channelId).filter { entry in
            entry.end > window.start && entry.start < window.end
        }
    }

    private func programmeCell(_ entry: IPTVEPGEntry, now: Date) -> some View {
        let start = max(entry.start, window.start)
        let end = min(entry.end, window.end)
        let x = xOffset(for: start)
        let width = max(Theme.px(48), CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - Theme.px(4))
        let isLive = entry.isAiring(at: now)
        return Button {
            let name = IPTVStore.shared.channel(id: channelId)?.name ?? ""
            onOpenProgram(
                GuideProgramSelection(channelId: channelId, channelName: name, entry: entry)
            )
        } label: {
            Text(entry.title)
                .font(Theme.font(Theme.xs, .medium))
                .lineLimit(2)
                .padding(.horizontal, Theme.px(8))
                .frame(width: width, height: rowHeight - Theme.px(8), alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(6), style: .continuous)
                        .fill(isLive ? Theme.brand500.opacity(0.35) : Theme.gray800)
                )
                .overlay(alignment: .topLeading) {
                    if isLive {
                        Text(L("Now"))
                            .font(Theme.font(Theme.xs, .semibold))
                            .foregroundStyle(Theme.brand500)
                            .padding(.leading, Theme.px(8))
                            .padding(.top, Theme.px(2))
                    }
                }
        }
        .buttonStyle(CardStyle())
        .modifier(GuideFocusReporter(onFocused: { onFocusProgram(entry) }))
        .offset(x: x)
    }

    private func xOffset(for date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(window.start) / 3600
        return CGFloat(hours) * hourWidth
    }
}

/// Fiche programme EPG — synopsis si présent ; Play = zap live (pas de catch-up).
struct GuideProgramDetailView: View {
    let detail: GuideProgramSelection
    let onPlay: () -> Void
    let onClose: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let entry = detail.entry
            let isLive = entry.isAiring(at: now)
            let synopsis = entry.summary?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let hasSynopsis = !(synopsis ?? "").isEmpty

            ZStack {
                Theme.gray900.ignoresSafeArea()
                VStack(alignment: .leading, spacing: Theme.px(24)) {
                    VStack(alignment: .leading, spacing: Theme.px(10)) {
                        Text(detail.channelName)
                            .font(Theme.font(Theme.sm, .semibold))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)

                        HStack(alignment: .firstTextBaseline, spacing: Theme.px(12)) {
                            Text(entry.title)
                                .font(Theme.font(Theme.xl2, .semibold))
                                .lineLimit(3)
                            if isLive {
                                Text(L("Now"))
                                    .font(Theme.font(Theme.sm, .semibold))
                                    .foregroundStyle(Theme.brand500)
                                    .padding(.horizontal, Theme.px(10))
                                    .padding(.vertical, Theme.px(4))
                                    .background(
                                        Capsule().fill(Theme.brand500.opacity(0.2))
                                    )
                            }
                        }

                        Text(
                            Self.timeRange.string(from: entry.start)
                                + " – "
                                + Self.timeRange.string(from: entry.end)
                        )
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray300)

                        PlaybackProgressBar(
                            progress: airedShare(from: entry.start, to: entry.end, now: now) * 100,
                            height: Theme.px(4),
                            capsule: true
                        )
                        .frame(maxWidth: Theme.px(520))
                        .opacity(isLive ? 1 : 0.25)
                    }

                    ScrollView {
                        Text(
                            hasSynopsis
                                ? (synopsis ?? "")
                                : L("No description for this programme.")
                        )
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(hasSynopsis ? Theme.gray200 : Theme.gray400)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: Theme.px(360))

                    HStack(spacing: Theme.px(20)) {
                        Button(L("Play"), action: onPlay)
                            .buttonStyle(.borderedProminent)
                        Button(L("Back"), action: onClose)
                            .buttonStyle(.bordered)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Theme.px(80))
                .padding(.vertical, Theme.px(60))
                .frame(maxWidth: Theme.px(980), alignment: .leading)
            }
        }
    }

    private static let timeRange: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

#if DEBUG
#Preview("Guide — chargement") {
    EPGRowStatusView(state: .loading)
        .padding()
        .frame(width: 400)
        .background(Theme.background)
}

#Preview("Guide — sans guide") {
    EPGRowStatusView(state: .unavailable(.noMatch))
        .padding()
        .frame(width: 400)
        .background(Theme.background)
}

#Preview("Guide — échec") {
    EPGRowStatusView(state: .unavailable(.downloadFailed(retryInMinutes: 5)), onRetry: {})
        .padding()
        .frame(width: 400)
        .background(Theme.background)
}

#Preview("Sans fournisseur") {
    LiveTVEmptyProviderCard(onAdd: {})
        .background(Theme.background)
}
#endif
