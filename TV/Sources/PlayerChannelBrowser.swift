import EnglobeDCore
import IPTVKit
import SwiftUI

/// Overlay in-player : rail catégories + liste chaînes (tvOS).
/// Pas de 2ᵉ flux — sélection = zap debounce côté player ; EPG now/next viewport only.
struct PlayerChannelBrowser: View {
    let currentChannelId: String
    /// Id en cours de zap (debounce) — highlight « en attente ».
    var pendingChannelId: String? = nil
    let onSelect: (_ channelId: String, _ categoryId: String) -> Void
    let onClose: () -> Void

    @ObservedObject private var iptv = IPTVStore.shared
    @State private var group: String = UserDefaults.standard.string(forKey: ShellStateRestore.iptvCategoryKey)
        ?? IPTVCatalogService.allCategoryId
    @State private var channelIndexById: [String: Int] = [:]
    @FocusState private var focusedChannelId: String?
    @Namespace private var browserScope
    @Environment(\.displayScale) private var displayScale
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

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            HStack(spacing: 0) {
                categoryRail
                channelList
            }
            .frame(width: Theme.px(820))
            .frame(maxHeight: .infinity)
            .background(
                LinearGradient(
                    colors: [Color(white: 0.07).opacity(0.97), Color(white: 0.07).opacity(0.92)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.px(0), style: .continuous))
        }
        .focusScope(browserScope)
        .focusSection()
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
            UserDefaults.standard.set(group, forKey: ShellStateRestore.iptvCategoryKey)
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
                    } label: {
                        Text(category.name)
                            .font(Theme.font(Theme.base, .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Theme.px(16))
                            .padding(.vertical, Theme.px(14))
                    }
                    .buttonStyle(BrowserRowStyle(selected: category.id == group))
                }
            }
            .padding(.vertical, Theme.px(28))
            .padding(.leading, Theme.px(12))
            .padding(.trailing, Theme.px(8))
        }
        .frame(width: Theme.px(260))
        .focusSection()
    }

    // MARK: - Liste

    private var channelList: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(categories.first { $0.id == group }?.name ?? L("Channels"))
                .font(Theme.font(Theme.lg, .semibold))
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
                                isPlaying: id == playingId
                            ) {
                                onSelect(id, group)
                                onClose()
                            }
                            .focused($focusedChannelId, equals: id)
                            .prefersDefaultFocus(id == preferredFocusId, in: browserScope)
                            .onAppear {
                                guard let index = channelIndexById[id] else { return }
                                prefetchAround(index)
                            }
                        }
                    }
                    .padding(.horizontal, Theme.px(12))
                    .padding(.bottom, Theme.px(40))
                }
                .focusSection()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Helpers

    private var preferredFocusId: String {
        if channelIndexById[currentChannelId] != nil { return currentChannelId }
        return channelIds.first ?? currentChannelId
    }

    private func resolveInitialGroup() {
        let saved = UserDefaults.standard.string(forKey: ShellStateRestore.iptvCategoryKey)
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

// MARK: - Rangée

private struct BrowserChannelRow: View {
    @ObservedObject private var epg = IPTVEPGSignal.shared
    let channelId: String
    let isPlaying: Bool
    let onPlay: () -> Void

    private static let logoSize = CGSize(width: Theme.px(96), height: Theme.px(54))

    var body: some View {
        let _ = epg.revision
        let channel = IPTVStore.shared.channel(id: channelId)
        let pair = IPTVStore.shared.nowAndNext(for: channelId, at: Date())
        let item = channel?.asItem(now: pair.now)

        Button(action: onPlay) {
            HStack(spacing: Theme.px(14)) {
                ZStack {
                    if let item {
                        ChannelLogo(channel: item, targetSize: Self.logoSize)
                    } else {
                        RoundedRectangle(cornerRadius: Theme.px(6), style: .continuous)
                            .fill(Theme.gray800)
                    }
                }
                .frame(width: Self.logoSize.width, height: Self.logoSize.height)

                VStack(alignment: .leading, spacing: Theme.px(4)) {
                    HStack(spacing: Theme.px(8)) {
                        Text(channel?.name ?? "")
                            .font(Theme.font(Theme.base, .semibold))
                            .lineLimit(1)
                        if isPlaying {
                            Text(L("Live"))
                                .font(Theme.font(Theme.xs, .semibold))
                                .padding(.horizontal, Theme.px(8))
                                .padding(.vertical, Theme.px(2))
                                .background(Capsule().fill(Theme.brand500.opacity(0.9)))
                        }
                    }
                    BrowserChannelEPG(channelId: channelId, fallbackTitle: pair.now?.title)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.px(12))
            .padding(.vertical, Theme.px(10))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(BrowserRowStyle(selected: isPlaying))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text([
            channel?.name,
            pair.now?.title,
        ].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityHint(pair.next.map { L("Next: %@", $0.title) } ?? "")
    }
}

private struct BrowserChannelEPG: View {
    @ObservedObject private var epg = IPTVEPGSignal.shared
    let channelId: String
    let fallbackTitle: String?

    var body: some View {
        let _ = epg.revision
        let state = IPTVStore.shared.epgRowState(
            for: channelId,
            minProgrammes: 1,
            isPrefetching: false
        )
        switch state {
        case .loading:
            RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                .fill(Theme.gray800)
                .frame(height: Theme.px(14))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(1)
        case .unavailable(.downloadFailed(let minutes)):
            Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(1)
        case .loaded:
            Text(fallbackTitle ?? L("Live"))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray300)
                .lineLimit(1)
        }
    }
}

/// Rangée focusable — fond blanc au focus, teinte si sélectionnée hors focus.
private struct BrowserRowStyle: ButtonStyle {
    var selected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, selected: selected)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label
        let selected: Bool

        var body: some View {
            label
                .foregroundStyle(focused ? Color.black : Color.white)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                        .fill(focused ? Color.white : (selected ? Color.white.opacity(0.12) : Color.clear))
                )
                .scaleEffect(focused ? 1.02 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}
