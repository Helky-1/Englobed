import IPTVKit
import SwiftUI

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

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = GuideUIKitTheme.rowHeight
    private let labelWidth = GuideUIKitTheme.labelWidth
    private let preferredHourWidth = GuideUIKitTheme.preferredHourWidth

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
                LazyVStack(
                    alignment: .leading,
                    spacing: EnglobedDesign.space16,
                    pinnedViews: [.sectionHeaders]
                ) {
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
                        .background(EnglobedDesign.opaqueSurface)
                    }
                }
                .padding(.vertical, EnglobedDesign.space40)
                .padding(.bottom, GuideUIKitTheme.contentBottom)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollClipDisabled()
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func hourWidth(for containerWidth: CGFloat) -> CGFloat {
        let laneBudget = max(
            EnglobedDesign.space64,
            containerWidth - labelWidth - GuideUIKitTheme.gutter
        )
        if preferredHourWidth * windowHours <= laneBudget {
            return preferredHourWidth
        }
        return laneBudget / windowHours
    }
}

struct GuideTimelineHeader: View {
    let window: (start: Date, end: Date)
    let labelWidth: CGFloat
    let hourWidth: CGFloat
    let totalWidth: CGFloat

    @ScaledMetric(relativeTo: .caption2) private var laneHeight: CGFloat = GuideUIKitTheme.headerLaneHeight
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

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
                Color.clear
                    .frame(width: labelWidth, height: laneHeight)
                    .padding(.trailing, GuideUIKitTheme.gutter)
                    .background(
                        EnglobedDesign.opaqueSurface.opacity(reduceTransparency ? 1 : 0.55)
                    )
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(hourTicks, id: \.self) { tick in
                            Text(Self.timeLabel.string(from: tick))
                                .font(EnglobedDesign.font(.caption2, .medium))
                                .foregroundStyle(EnglobedDesign.tertiaryText)
                                .frame(width: tickWidth, height: laneHeight, alignment: .bottomLeading)
                        }
                    }
                    if nowInWindow {
                        nowMarker(at: now)
                    }
                }
                .frame(width: totalWidth, height: laneHeight, alignment: .leading)
            }
            .padding(.bottom, EnglobedDesign.space8)
        }
    }

    private func nowMarker(at now: Date) -> some View {
        let x = CGFloat(now.timeIntervalSince(window.start) / 3600) * hourWidth
        return VStack(spacing: EnglobedDesign.space8) {
            Text(L("Now"))
                .font(EnglobedDesign.font(.caption2, .semibold))
                .foregroundStyle(reduceTransparency ? LiveTVStyle.textPrimary : LiveTVStyle.progress)
                .padding(.horizontal, EnglobedDesign.space8)
                .padding(.vertical, 4)
                .background(
                    reduceTransparency
                        ? EnglobedDesign.opaqueSurface
                        : LiveTVStyle.progress.opacity(0.18),
                    in: .rect(cornerRadius: EnglobedDesign.badgeRadius)
                )
            Rectangle()
                .fill(LiveTVStyle.progress)
                .frame(width: 2, height: 10)
        }
        .offset(x: max(0, x - EnglobedDesign.space24))
        .allowsHitTesting(false)
    }

    private static let timeLabel: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

struct GuideFocusReporter: ViewModifier {
    @Environment(\.isFocused) private var focused
    let onFocused: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: focused) { _, on in
            if on { onFocused() }
        }
    }
}

struct GuideChannelRow: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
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
                ZStack(alignment: .leading) {
                    guideLane(at: now)
                    if nowInWindow {
                        Rectangle()
                            .fill(LiveTVStyle.progress)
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
            let display = IPTVChannelDisplayName.make(raw: channel.name)
            Button { playId(channelId) } label: {
                HStack(spacing: EnglobedDesign.space16) {
                    ChannelLogo(channel: item, targetSize: GuideUIKitTheme.channelLogoSize)
                        .frame(
                            width: GuideUIKitTheme.channelLogoSize.width,
                            height: GuideUIKitTheme.channelLogoSize.height
                        )
                    GuideStationText(
                        name: display.name,
                        quality: display.quality,
                        nowTitle: pair.now?.title ?? L("Live")
                    )
                }
                .padding(.horizontal, EnglobedDesign.space8)
                .frame(width: labelWidth, alignment: .leading)
                .modifier(GuideFocusReporter(onFocused: onFocusChannel))
            }
            .buttonStyle(
                LiveTVChromeButtonStyle(shape: .rounded(EnglobedDesign.thumbnailRadius))
            )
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
            Rectangle()
                .fill(EnglobedDesign.opaqueSurface.opacity(reduceTransparency ? 1 : 0.35))
            if programmes.isEmpty {
                EPGRowStatusView(
                    state: state == .loaded ? .unavailable(.noMatch) : state,
                    onRetry: onRetryGuide
                )
                .padding(.horizontal, EnglobedDesign.space16)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(programmes, id: \.id) { entry in
                    programmeCell(entry, now: now)
                }
            }
        }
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
        // Largeur fidèle à la durée réelle : aucun plancher qui ferait recouvrir
        // le voisin. Sous le seuil de lisibilité, cellule sans texte (titre VoiceOver).
        let width = max(
            1,
            CGFloat(end.timeIntervalSince(start) / 3600) * hourWidth - EnglobedDesign.space8
        )
        let isLive = entry.isAiring(at: now)
        let title = isLive ? "\(L("Now")) · \(entry.title)" : entry.title
        let showsTitle = width - EnglobedDesign.space16 * 2 >= GuideUIKitTheme.minimumReadableTitleWidth
        return Button {
            let name = IPTVStore.shared.channel(id: channelId)?.name ?? ""
            onOpenProgram(
                GuideProgramSelection(channelId: channelId, channelName: name, entry: entry)
            )
        } label: {
            Group {
                if showsTitle {
                    Text(title)
                        .font(EnglobedDesign.font(.caption2, .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, EnglobedDesign.space16)
            .frame(
                width: width,
                height: rowHeight - EnglobedDesign.space16,
                alignment: .leading
            )
            .modifier(GuideFocusReporter(onFocused: { onFocusProgram(entry) }))
        }
        .accessibilityLabel(Text(title))
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .rounded(EnglobedDesign.thumbnailRadius),
                appearance: .surface,
                isSelected: isLive,
                showsBorder: false
            )
        )
        .offset(x: x, y: EnglobedDesign.space8)
    }

    private func xOffset(for date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(window.start) / 3600
        return CGFloat(hours) * hourWidth
    }
}

private struct GuideStationText: View {
    let name: String
    let quality: IPTVChannelDisplayQuality?
    let nowTitle: String
    @Environment(\.isFocused) private var focused

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
            // Nom en entier : aucune troncature, la rangée grandit si besoin.
            Text(name)
                .font(EnglobedDesign.font(.body, .semibold))
                .foregroundStyle(LiveTVStyle.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: EnglobedDesign.space8) {
                if let quality {
                    QualityBadge(text: quality.rawValue, invertsOnFocus: false)
                }
                Text(L("Now: %@", nowTitle))
                    .font(EnglobedDesign.font(.caption2))
                    .foregroundStyle(focused ? LiveTVStyle.textSecondaryFocused : LiveTVStyle.textSecondary)
                    .lineLimit(1)
            }
        }
    }
}
