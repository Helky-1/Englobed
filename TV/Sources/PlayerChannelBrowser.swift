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
    @State private var railVisible = false
    @FocusState private var focusedChannelId: String?
    @FocusState private var focusedCategoryId: String?
    @Namespace private var browserScope
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var logoPrefetchTask: Task<Void, Never>?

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

    private var channelIds: [String] {
        _ = iptv.catalogRevision
        return iptv.orderedChannelIds(categoryId: group)
    }

    private var playingId: String { pendingChannelId ?? currentChannelId }

    private var currentCategoryName: String {
        categories.first { $0.id == group }?.name ?? L("Channels")
    }

    private var panelWidth: CGFloat {
        Theme.px(railVisible ? 820 : 560)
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
        .animation(reduceMotion ? nil : Motion.ease(Motion.base), value: railVisible)
        .onExitCommand { handleMenu() }
        .onAppear {
            resolveInitialGroup()
            rebuildIndex(channelIds)
            focusedChannelId = preferredFocusId
        }
        .task(id: group) {
            await seedEPG()
        }
        .onDisappear {
            logoPrefetchTask?.cancel()
            logoPrefetchTask = nil
        }
        .onChange(of: group) { _, _ in
            Preferences.set(group, for: .liveGroup)
            IPTVStore.shared.invalidateZapWorkspace()
            rebuildIndex(channelIds)
            focusedChannelId = preferredFocusId
        }
        .onChange(of: iptv.catalogRevision) { _, _ in
            rebuildIndex(channelIds)
        }
        .onChange(of: currentChannelId) { _, newId in
            if channelIndexById[newId] != nil {
                focusedChannelId = newId
            }
        }
        .onChange(of: pendingChannelId) { _, newId in
            guard let newId, channelIndexById[newId] != nil else { return }
            focusedChannelId = newId
        }
    }

    // MARK: - Fond

    @ViewBuilder
    private var panelBackground: some View {
        if reduceTransparency {
            Color(white: 0.07)
        } else {
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(
                        LinearGradient(
                            colors: [Color.black, Color.black.opacity(0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                LinearGradient(
                    colors: [Color.black.opacity(0.85), Color.black.opacity(0)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
    }

    // MARK: - Rail

    private var categoryRail: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(6)) {
                Text(L("Categories"))
                    .font(Theme.font(Theme.sm, .semibold))
                    .foregroundStyle(Theme.gray400)
                    .padding(.horizontal, Theme.px(16))
                    .padding(.bottom, Theme.px(4))

                ForEach(categories) { category in
                    Button {
                        group = category.id
                        dismissRail()
                    } label: {
                        Text(category.name)
                            .font(Theme.font(Theme.base, .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.px(16))
                            .padding(.vertical, Theme.px(14))
                    }
                    .buttonStyle(BrowserRowStyle(selected: category.id == group))
                    .focused($focusedCategoryId, equals: category.id)
                    .onMoveCommand { direction in
                        if direction == .right { dismissRail() }
                    }
                }
            }
            .padding(.vertical, Theme.px(28))
            .padding(.leading, Theme.px(12))
            .padding(.trailing, Theme.px(8))
        }
        .frame(width: Theme.px(260))
        .focusSection()
        .accessibilityElement(children: .contain)
        .accessibilityHint(L("Select a category or press Right to return to channels"))
    }

    // MARK: - Liste

    private var channelList: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(L("%@ · %ld", currentCategoryName, channelIds.count))
                .font(Theme.font(Theme.xs, .semibold))
                .foregroundStyle(Theme.gray400)
                .textCase(.uppercase)
                .padding(.horizontal, Theme.px(20))
                .padding(.top, Theme.px(28))

            if channelIds.isEmpty {
                Text(L("No channels in this group."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .padding(.horizontal, Theme.px(20))
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.px(6)) {
                        ForEach(channelIds, id: \.self) { id in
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
                                prefetchAround(index)
                            }
                        }
                    }
                    .padding(.horizontal, Theme.px(12))
                    .padding(.bottom, Theme.px(12))
                }
                .focusSection()
            }

            if !railVisible {
                Text(L("‹ Categories · Select to switch"))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .padding(.horizontal, Theme.px(20))
                    .padding(.bottom, Theme.px(24))
                    .accessibilityHint(L("Press Left to open categories"))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Rail show / hide / Menu

    private func showRail() {
        guard !railVisible else {
            focusedCategoryId = group
            return
        }
        if reduceMotion {
            railVisible = true
        } else {
            withAnimation(Motion.ease(Motion.base)) { railVisible = true }
        }
        focusedCategoryId = group
    }

    private func dismissRail() {
        guard railVisible else {
            focusedChannelId = preferredFocusId
            return
        }
        if reduceMotion {
            railVisible = false
        } else {
            withAnimation(Motion.ease(Motion.base)) { railVisible = false }
        }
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
        return channelIds.first ?? currentChannelId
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

    private func rebuildIndex(_ ids: [String]) {
        var map = [String: Int](minimumCapacity: ids.count)
        for (i, id) in ids.enumerated() { map[id] = i }
        channelIndexById = map
    }

    private func seedEPG() async {
        let slice = Array(channelIds.prefix(48))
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
        let ids = channelIds
        guard !ids.isEmpty else { return }
        let lo = max(0, index - 8)
        let hi = min(ids.count, index + 32)
        guard lo < hi else { return }
        let slice = Array(ids[lo..<hi])
        scheduleLogoPrefetch(slice)
        Task { await iptv.prefetchEPG(for: slice, limit: 2) }
    }

    private var logoPixels: CGFloat {
        ImageMemoryCache.maxPixelSize(
            for: CGSize(width: Theme.px(96), height: Theme.px(54)),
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
