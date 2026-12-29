import EnglobeDCore
import IPTVKit
import SwiftUI

/// Overlay in-player : liste chaînes (rail catégories à la demande).
/// Pas de 2ᵉ flux — sélection = zap debounce côté player ; EPG now/next viewport only.
struct PlayerChannelBrowser: View {
    let currentChannelId: String
    /// Id en cours de zap (debounce) — highlight « en attente ».
    var pendingChannelId: String? = nil
    let onSelect: (_ channelId: String, _ categoryId: String) -> Void
    let onClose: () -> Void

    @Bindable private var iptv = IPTVStore.shared
    @State private var group: String = IPTVCatalogService.allCategoryId
    @State private var channelIndexById: [String: Int] = [:]
    @State private var renderedChannelIds: [String] = []
    @State private var uiWindow = LiveTVChannelUIWindow.make(totalCount: 0, preferredIndex: nil)
    @State private var railVisible = false
    @FocusState private var focusedChannelId: String?
    @FocusState private var focusedCategoryId: String?
    @Namespace private var browserScope
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoPrefetchTask: Task<Void, Never>?
    @State private var windowApplyTask: Task<Void, Never>?
    @State private var pendingWindowExpandIndex: Int?
    @State private var didResolveInitialGroup = false

    private var categories: [IPTVCategory] {
        var list: [IPTVCategory] = [
            IPTVCategory(id: IPTVCatalogService.allCategoryId, name: L("All channels")),
        ]
        if !RecentChannels.ids.isEmpty {
            list.append(IPTVCategory(id: IPTVCatalogService.recentCategoryId, name: L("Recent")))
        }
        list.append(contentsOf: iptv.categories)
        return list
    }

    /// Mémoire uniquement si la fenêtre couvre la catégorie (≤ softCap).
    private func memoryOrderedIdsIfCovered() -> [String] {
        guard uiWindow.coversAll else { return [] }
        _ = iptv.catalogRevision
        return iptv.orderedChannelIds(categoryId: group)
    }

    private var playingId: String { pendingChannelId ?? currentChannelId }

    private var currentCategoryName: String {
        categories.first { $0.id == group }?.name ?? L("Channels")
    }

    private var panelWidth: CGFloat {
        railVisible ? 1200 : 840
    }

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                if railVisible {
                    categoryRail
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                channelList
            }
            .frame(width: panelWidth)
            .frame(maxHeight: .infinity)
            .background { panelBackground }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .focusScope(browserScope)
        .focusSection()
        .animation(
            reduceMotion ? nil : .easeOut(duration: EnglobedTheme.Design.fadeBase),
            value: railVisible
        )
        .onExitCommand { handleMenu() }
        .task(id: "\(group)|\(iptv.catalogRevision)") {
            if !didResolveInitialGroup {
                resolveInitialGroup()
                didResolveInitialGroup = true
            }
            await resetUIWindow()
            if railVisible {
                focusedChannelId = nil
                focusedCategoryId = group
            } else {
                focusedCategoryId = nil
                focusedChannelId = preferredFocusId
            }
            await seedEPG()
        }
        .onDisappear {
            logoPrefetchTask?.cancel()
            logoPrefetchTask = nil
            windowApplyTask?.cancel()
            windowApplyTask = nil
            pendingWindowExpandIndex = nil
        }
        .onChange(of: group) { _, _ in
            Preferences.set(group, for: .liveGroup)
            IPTVStore.shared.invalidateZapWorkspace()
        }
        .onChange(of: currentChannelId) { _, newId in
            if let index = iptv.channelAbsoluteIndex(newId, categoryId: group) {
                expandUIWindowIfNeeded(around: index)
            }
            if !railVisible, channelIndexById[newId] != nil {
                focusedCategoryId = nil
                focusedChannelId = newId
            }
        }
        .onChange(of: pendingChannelId) { _, newId in
            guard let newId else { return }
            if let index = iptv.channelAbsoluteIndex(newId, categoryId: group) {
                expandUIWindowIfNeeded(around: index)
            }
            guard !railVisible, channelIndexById[newId] != nil else { return }
            focusedCategoryId = nil
            focusedChannelId = newId
        }
    }

    // MARK: - Fond

    private var panelBackground: some View {
        Color.clear.englobedGlass(
            shape: RoundedRectangle(
                cornerRadius: EnglobedTheme.Design.panelRadius,
                style: .continuous
            )
        )
        .glassEffectTransition(.materialize)
    }

    // MARK: - Rail

    private var categoryRail: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                Text(L("Categories"))
                    .font(EnglobedTheme.Design.font(.caption1, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .padding(.horizontal, EnglobedTheme.Design.space8)
                    .padding(.bottom, EnglobedTheme.Design.space16)

                ForEach(categories) { category in
                    ListRow(
                        title: category.name,
                        isSelected: category.id == group,
                        action: {
                            group = category.id
                            dismissRail()
                        }
                    )
                    .focused($focusedCategoryId, equals: category.id)
                    .onMoveCommand { direction in
                        if direction == .right { dismissRail() }
                    }
                }
            }
            .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
            .padding(.leading, EnglobedTheme.Design.pageHorizontalMargin)
            .padding(.trailing, EnglobedTheme.Design.space24)
        }
        .frame(width: 400)
        .focusSection()
        .accessibilityElement(children: .contain)
        .accessibilityHint(L("Select a category or press Right to return to channels"))
    }

    // MARK: - Liste

    private var channelList: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(L("%@ · %ld", currentCategoryName, uiWindow.totalCount))
                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .textCase(.uppercase)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if uiWindow.totalCount == 0 {
                EnglobedMessageStateView(
                    kind: .empty,
                    message: L("No channels in this group.")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        ForEach(renderedChannelIds, id: \.self) { id in
                            BrowserChannelRow(
                                channelId: id,
                                number: (channelIndexById[id] ?? 0) + 1,
                                isPlaying: id == playingId
                            ) {
                                onSelect(id, group)
                                onClose()
                            }
                            .focused($focusedChannelId, equals: id)
                            .prefersDefaultFocus(id == preferredFocusId, in: browserScope)
                            .onMoveCommand { direction in
                                if direction == .left { showRail() }
                            }
                            .onAppear {
                                guard let index = channelIndexById[id] else { return }
                                expandUIWindowIfNeeded(around: index)
                                prefetchAround(index)
                            }
                        }
                    }
                    .padding(.horizontal, EnglobedTheme.Design.space40)
                    .padding(.vertical, EnglobedTheme.Design.space16)
                    .padding(.bottom, EnglobedTheme.Design.space40)
                }
                .focusSection()
            }

            if !railVisible {
                Text(L("‹ Categories · Select to switch"))
                    .font(EnglobedTheme.Design.font(.caption2))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHint(L("Press Left to open categories"))
            }
        }
        .padding(.leading, railVisible ? EnglobedTheme.Design.space40 : EnglobedTheme.Design.pageHorizontalMargin)
        .padding(.trailing, EnglobedTheme.Design.pageHorizontalMargin)
        .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Rail show / hide / Menu

    private func showRail() {
        guard !railVisible else {
            focusedChannelId = nil
            focusedCategoryId = group
            return
        }
        if reduceMotion {
            railVisible = true
        } else {
            withAnimation(.easeOut(duration: EnglobedTheme.Design.fadeBase)) { railVisible = true }
        }
        focusedChannelId = nil
        focusedCategoryId = group
    }

    private func dismissRail() {
        guard railVisible else {
            focusedCategoryId = nil
            focusedChannelId = preferredFocusId
            return
        }
        if reduceMotion {
            railVisible = false
        } else {
            withAnimation(.easeOut(duration: EnglobedTheme.Design.fadeBase)) { railVisible = false }
        }
        focusedCategoryId = nil
        focusedChannelId = preferredFocusId
    }

    private func handleMenu() {
        if railVisible {
            dismissRail()
        } else {
            onClose()
        }
    }

    // MARK: - Helpers

    private var preferredFocusId: String {
        if channelIndexById[currentChannelId] != nil { return currentChannelId }
        if iptv.channelAbsoluteIndex(currentChannelId, categoryId: group) != nil {
            return currentChannelId
        }
        return renderedChannelIds.first ?? currentChannelId
    }

    private func resolveInitialGroup() {
        let saved = Preferences.string(.liveGroup)
            ?? IPTVCatalogService.allCategoryId
        // Test O(1) via index catégorie / id — pas de scan du catalogue « All ».
        if categoryContains(saved, channelId: currentChannelId) {
            group = saved
            return
        }
        if RecentChannels.ids.contains(currentChannelId) {
            group = IPTVCatalogService.recentCategoryId
            return
        }
        if let catId = iptv.channel(id: currentChannelId)?.categoryId,
           iptv.categories.contains(where: { $0.id == catId }) {
            group = catId
            return
        }
        group = IPTVCatalogService.allCategoryId
    }

    private func categoryContains(_ categoryId: String, channelId: String) -> Bool {
        if categoryId == IPTVCatalogService.allCategoryId {
            return iptv.channel(id: channelId) != nil
        }
        if categoryId == IPTVCatalogService.recentCategoryId {
            return RecentChannels.ids.contains(channelId)
        }
        if let catId = iptv.channel(id: channelId)?.categoryId {
            return catId == categoryId
        }
        // Fallback rare (catégorie absente sur la fiche) — liste déjà indexée.
        return iptv.orderedChannelIds(categoryId: categoryId).contains(channelId)
    }

    private func resetUIWindow() async {
        windowApplyTask?.cancel()
        pendingWindowExpandIndex = nil
        let total = await iptv.channelCount(categoryId: group)
        let preferredIndex = iptv.channelAbsoluteIndex(currentChannelId, categoryId: group)
            ?? pendingChannelId.flatMap { iptv.channelAbsoluteIndex($0, categoryId: group) }
        uiWindow = LiveTVChannelUIWindow.make(totalCount: total, preferredIndex: preferredIndex)
        await applyUIWindow()
    }

    private func applyUIWindow() async {
        await IPTVSignpost.interval("ui.window") {
            let bounds = (uiWindow.lowerBound, uiWindow.upperBound)
            if uiWindow.coversAll {
                guard !Task.isCancelled else { return }
                let ids = memoryOrderedIdsIfCovered()
                let page = uiWindow.slice(from: ids)
                if page == renderedChannelIds, channelIndexById.count == page.count {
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

    private func expandUIWindowIfNeeded(around absoluteIndex: Int) {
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

    private func seedEPG() async {
        var slice = renderedChannelIds
        if slice.isEmpty, uiWindow.totalCount > 0 {
            slice = await iptv.pagedChannelIds(
                categoryId: group,
                offset: uiWindow.lowerBound,
                limit: max(uiWindow.count, 1)
            )
        }
        slice = Array(slice.prefix(48))
        guard !slice.isEmpty else { return }
        let pixels = logoPixels
        async let logos: Void = ImageMemoryCache.prefetch(
            iptv.logoURLs(for: slice),
            maxPixelSize: pixels
        )
        await iptv.prefetchEPG(for: slice, limit: 2)
        _ = await logos
    }

    private func prefetchAround(_ index: Int) {
        Task {
            guard let bounds = LiveTVViewportPrefetch.pageBounds(
                around: index,
                ahead: 32,
                behind: 8,
                totalCount: uiWindow.totalCount
            ) else { return }
            let slice: [String]
            if uiWindow.coversAll {
                let ids = memoryOrderedIdsIfCovered()
                guard bounds.offset < ids.count else { return }
                let hi = min(ids.count, bounds.offset + bounds.limit)
                slice = Array(ids[bounds.offset..<hi])
            } else {
                slice = await iptv.pagedChannelIds(
                    categoryId: group,
                    offset: bounds.offset,
                    limit: bounds.limit
                )
            }
            guard !slice.isEmpty else { return }
            scheduleLogoPrefetch(slice)
            await iptv.prefetchEPG(for: slice, limit: 2)
        }
    }

    private var logoPixels: CGFloat {
        ImageMemoryCache.maxPixelSize(
            for: BrowserChannelRow.logoSize,
            scale: displayScale
        )
    }

    private func scheduleLogoPrefetch(_ ids: [String]) {
        logoPrefetchTask?.cancel()
        let urls = iptv.logoURLs(for: ids)
        let pixels = logoPixels
        let task = Task {
            await ImageMemoryCache.prefetch(urls, maxPixelSize: pixels)
        }
        logoPrefetchTask = task
    }
}
