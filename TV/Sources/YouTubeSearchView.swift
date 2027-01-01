import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeSearchView: View {
    @State private var store: YouTubeStore
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var searchText = ""
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.resetFocus) private var resetFocus
    @Namespace private var scope

    @MainActor init(store: YouTubeStore? = nil) {
        let resolved = store ?? YouTubeStore()
        resolved.select(.search)
        _store = State(initialValue: resolved)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            YouTubeSearchFiltersView(
                selection: store.searchFilter,
                onSelect: store.selectSearchFilter
            )
            ScrollView {
                VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
                    YouTubeSearchAuxiliaryView(
                        suggestions: store.suggestions,
                        history: store.searchQuery.isEmpty ? localData.searchHistory : [],
                        suggestionsUnavailable: store.suggestionsUnavailable,
                        onSelect: selectSuggestion,
                        onClearHistory: clearSearchHistory
                    )
                    YouTubeBrowserContentView(
                        store: store,
                        onOpen: open,
                        onOpenItem: openItem,
                        focusNamespace: scope
                    )
                }
            }
            .scrollIndicators(.hidden)
        }
        .pagePadding()
        .navigationTitle(L("Search YouTube"))
        .focusScope(scope)
        .searchable(text: $searchText, placement: .automatic, prompt: L("Search YouTube"))
        .searchFocused($searchFocused)
        .defaultFocus($searchFocused, true)
        .onSubmit(of: .search, submitSearch)
        .onExitCommand { dismiss() }
        .task(id: isActive) {
            guard isActive else { return }
            await localData.load()
        }
        .task(id: "\(searchText)-\(isActive)") {
            guard isActive else {
                store.cancelSuggestions()
                return
            }
            store.updateSuggestions(for: searchText)
        }
        .onChange(of: searchText) { _, newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.clearSearch()
            }
        }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
        .fullScreenCover(item: $collectionItem) { item in
            YouTubeCollectionView(item: item)
        }
        .onDisappear { store.cancelSuggestions() }
        .youTubeItemMenu(
            play: play,
            openChannel: openCollection,
            showInfo: openInfo,
            removeWatchLater: { videoID in self.removeWatchLater(videoID) }
        )
        .playFlow($choice)
    }

    private func submitSearch() {
        store.search(searchText)
    }

    private func selectSuggestion(_ query: String) {
        searchText = query
        store.search(query)
    }

    private func clearSearchHistory() {
        _ = localData.clearSearchHistory()
    }

    private func open(_ item: YouTubeDiscoveryItem) {
        if let video = item.video {
            openItem(YouTubeItemBridge.item(for: video))
        } else {
            openCollection(item)
        }
    }

    private func openItem(_ item: Item) {
        play(item, startMs: nil)
    }

    private func play(_ item: Item, startMs: Double?) {
        choice = YouTubePlayChoice.make(for: item, startMs: startMs)
    }

    private func openCollection(_ item: YouTubeDiscoveryItem) {
        collectionItem = item
    }

    private func removeWatchLater(_ videoID: YouTubeVideoID) {
        let cacheKey = YouTubeWatchLaterSectionView.roadmapFocusCacheKey
        let previousFocus = YouTubeFocusCache.id(for: cacheKey)
        let nextID = YouTubeLocalWatchLaterPolicy.focusID(
            afterRemoving: videoID,
            from: localData.watchLater
        )
        let write = localData.removeWatchLater(videoID)
        Task { @MainActor in
            await write.value
            guard !localData.watchLater.contains(where: { $0.videoID == videoID }) else {
                if let previousFocus {
                    YouTubeFocusCache.remember(previousFocus, for: cacheKey)
                } else {
                    YouTubeFocusCache.forget(for: cacheKey)
                }
                return
            }
            let restoredID = nextID.flatMap { candidate in
                localData.watchLater.contains { $0.videoID == candidate } ? candidate : nil
            } ?? localData.watchLater.first?.videoID
            if let restoredID {
                YouTubeFocusCache.remember(restoredID.rawValue, for: cacheKey)
                NotificationCenter.default.post(
                    name: YouTubeWatchLaterSectionView.roadmapDidRemove,
                    object: nil
                )
            } else {
                YouTubeFocusCache.forget(for: cacheKey)
                resetFocus(in: scope)
            }
        }
    }

    private func openInfo(_ item: Item) {
        detailItem = item
    }
}
