import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Zap / prefetch

extension LiveTVView {
    var guideWindow: (start: Date, end: Date) {
        guideWindow(at: Date())
    }

    func guideWindow(at now: Date) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let minute = calendar.component(.minute, from: now)
        let aligned = calendar.date(byAdding: .minute, value: -(minute % 30) - 30, to: now) ?? now
        let start = calendar.date(byAdding: .day, value: guideDayOffset, to: aligned) ?? aligned
        let end = calendar.date(byAdding: .hour, value: guideHours, to: start)
            ?? start.addingTimeInterval(TimeInterval(guideHours) * 3600)
        return (start, end)
    }

    var guideDayCaption: String {
        let formatter = Self.dayCaptionFormatter
        return formatter.string(from: guideWindow.start)
    }

    func play(_ channel: Item) {
        let nowTs = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: nowTs)
        guard gate.accepted else { return }
        lastPlayAt = gate.nextStamp
        RecentChannels.note(channel.id)
        choice = VersionChoice(item: channel, startMs: nil, mode: .straight)
    }

    func play(id: String) {
        guard let channel = iptv.channel(id: id) else { return }
        let pair = iptv.nowAndNext(for: id, at: Date())
        play(channel.asItem(now: pair.now))
    }

    /// Recalcule fenêtre UI + page d’ids (SQLite si possible, sinon mémoire).
    func resetUIWindow() async {
        windowApplyTask?.cancel()
        pendingWindowExpandIndex = nil
        let total = await iptv.channelCount(categoryId: group)
        let preferred = preferredChannelSeed ?? RecentChannels.ids.first
        let preferredIndex = preferred.flatMap { iptv.channelAbsoluteIndex($0, categoryId: group) }
        uiWindow = LiveTVChannelUIWindow.make(totalCount: total, preferredIndex: preferredIndex)
        await applyUIWindow()
    }

    func applyUIWindow() async {
        await IPTVSignpost.interval("ui.window") {
            let bounds = (uiWindow.lowerBound, uiWindow.upperBound)
            // Sous softCap : slice mémoire (déjà bornée). Au-delà : page ≤ maximumCount.
            if uiWindow.coversAll {
                guard !Task.isCancelled else { return }
                let ids = channelIds
                let page = uiWindow.slice(from: ids)
                if page == renderedChannelIds,
                   channelIndexById.count == page.count {
                    return
                }
                renderedChannelIds = page
                channelIndexById = uiWindow.absoluteIndexById(from: ids)
                return
            }
            let page = await iptv.pagedChannelIds(
                categoryId: group,
                offset: uiWindow.lowerBound,
                limit: uiWindow.count
            )
            guard !Task.isCancelled else { return }
            if page == renderedChannelIds,
               uiWindow.lowerBound == bounds.0,
               uiWindow.upperBound == bounds.1 {
                return
            }
            renderedChannelIds = page
            channelIndexById = uiWindow.absoluteIndexById(fromPage: page)
        }
    }

    /// Étend / glisse la fenêtre quand le focus / scroll approche un bord (debounce 80 ms).
    func expandUIWindowIfNeeded(around absoluteIndex: Int) {
        var window = uiWindow
        guard window.ensureVisible(index: absoluteIndex) else { return }
        uiWindow = window
        pendingWindowExpandIndex = absoluteIndex
        windowApplyTask?.cancel()
        windowApplyTask = Task {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            pendingWindowExpandIndex = nil
            await applyUIWindow()
        }
    }

    /// Refresh catalogue (force) puis EPG borné viewport — pas de guide mondial.
    func refreshCatalogAndEPG() async {
        await iptv.reload(force: true)
        await seedEPGPrefetch()
    }

    /// Prefetch viewport. `onlyIfUnderCovered` : no-op si assez de programmes (changement heures / jour).
    func seedEPGPrefetch(onlyIfUnderCovered: Bool = false) async {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let limit = guide ? IPTVCatalogService.maxProgrammesPerChannel : 2
        let budget = guide ? 28 : 48
        let logoSlice = Array(ids.prefix(budget))
        // Budget EPG réservé aux chaînes réelles (pas les bannières « ▬▬ FRANCE ▬▬ »).
        let epgSlice = nonSeparatorChannelIds(from: ids, budget: budget)
        let logoSide = guide
            ? CGSize(width: Theme.px(72), height: Theme.px(40))
            : CGSize(width: Theme.px(200), height: Theme.px(64))
        scheduleLogoPrefetch(iptv.logoURLs(for: logoSlice), targetSize: logoSide)
        guard !epgSlice.isEmpty else { return }
        if onlyIfUnderCovered, iptv.hasEPGCoverage(for: epgSlice, minProgrammes: limit) {
            return
        }
        epgPrefetch.request(ids: epgSlice, limit: limit)
    }

    func prefetchLogos(around index: Int, ahead: Int, behind: Int, targetSize: CGSize) {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let lo = max(0, index - behind)
        let hi = min(ids.count, index + ahead)
        guard lo < hi else { return }
        scheduleLogoPrefetch(iptv.logoURLs(for: Array(ids[lo..<hi])), targetSize: targetSize)
    }

    func scheduleLogoPrefetch(_ urls: [URL], targetSize: CGSize) {
        guard isActive else { return }
        logoPrefetchTask?.cancel()
        let pixels = ImageMemoryCache.maxPixelSize(for: targetSize, scale: displayScale)
        let task = Task {
            await ImageMemoryCache.prefetch(urls, maxPixelSize: pixels)
        }
        logoPrefetchTask = task
        if !isActive {
            task.cancel()
            logoPrefetchTask = nil
        }
    }

    func cancelLogoPrefetch() {
        logoPrefetchTask?.cancel()
        logoPrefetchTask = nil
    }

    func scheduleGuideSeed(onlyIfUnderCovered: Bool) {
        guideSeedTask?.cancel()
        guideSeedTask = Task {
            guard !Task.isCancelled else { return }
            await seedEPGPrefetch(onlyIfUnderCovered: onlyIfUnderCovered)
        }
    }

    func scheduleEPGResume() {
        epgResumeTask?.cancel()
        epgResumeTask = Task {
            guard !Task.isCancelled else { return }
            await iptv.refreshEPG(foregroundResume: true)
            guard !Task.isCancelled else { return }
            await seedEPGPrefetch()
        }
    }

    func cancelLiveTasks() {
        guideSeedTask?.cancel()
        guideSeedTask = nil
        epgResumeTask?.cancel()
        epgResumeTask = nil
        windowApplyTask?.cancel()
        windowApplyTask = nil
        pendingWindowExpandIndex = nil
        cancelLogoPrefetch()
        epgPrefetch.cancel()
    }

    func handleGuideViewport(first: Int, last: Int, direction: Int) {
        expandUIWindowIfNeeded(around: first)
        expandUIWindowIfNeeded(around: last)
        let ahead = direction >= 0 ? 28 : 12
        let behind = direction >= 0 ? 8 : 20
        requestEPGPrefetch(
            around: first,
            endIndex: last,
            ahead: ahead,
            behind: behind,
            limit: IPTVCatalogService.maxProgrammesPerChannel
        )
        prefetchLogos(
            around: first,
            ahead: ahead,
            behind: behind,
            targetSize: CGSize(width: Theme.px(72), height: Theme.px(40))
        )
    }

    func requestEPGPrefetch(
        around index: Int,
        endIndex: Int? = nil,
        ahead: Int,
        behind: Int,
        limit: Int
    ) {
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let lo = max(0, index - behind)
        let hi = min(ids.count, max(endIndex ?? index, index) + ahead)
        guard lo < hi else { return }
        let target = hi - lo
        var slice = Array(ids[lo..<hi]).filter { !isSeparatorChannelId($0) }
        var cursor = hi
        while slice.count < target, cursor < ids.count {
            let id = ids[cursor]
            cursor += 1
            if !isSeparatorChannelId(id) {
                slice.append(id)
            }
        }
        guard !slice.isEmpty else { return }
        epgPrefetch.request(ids: slice, limit: limit)
    }

    /// Parcourt `ids` dans l’ordre fournisseur ; saute les séparateurs jusqu’au budget.
    func nonSeparatorChannelIds(from ids: [String], budget: Int) -> [String] {
        guard budget > 0 else { return [] }
        var out: [String] = []
        out.reserveCapacity(min(budget, ids.count))
        for id in ids {
            if out.count >= budget { break }
            if isSeparatorChannelId(id) { continue }
            out.append(id)
        }
        return out
    }

    func isSeparatorChannelId(_ id: String) -> Bool {
        guard let name = iptv.channel(id: id)?.name else { return false }
        return IPTVChannelNameNormalizer.isSeparatorChannelName(name)
    }

    static func clampedHours(_ raw: Int?) -> Int {
        let value = raw ?? 6
        return guideHourOptions.contains(value) ? value : 6
    }

    static let dayCaptionFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return formatter
    }()
}
