import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct YouTubeBrowserView: View {
    @State private var store = YouTubeStore()
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var searchText = ""
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.resetFocus) private var resetFocus
    @Namespace private var scope

    var body: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            YouTubeHomeNavigationView(selection: store.section, onSelect: selectSection)
            if store.section == .search {
                YouTubeSearchBar(
                    text: $searchText,
                    isSearching: store.searchPhase == .loading,
                    onSubmit: submitSearch,
                    onClear: clearSearch,
                    focusNamespace: scope
                )
                YouTubeSearchFiltersView(
                    selection: store.searchFilter,
                    onSelect: store.selectSearchFilter
                )
            } else if store.section == .explore {
                YouTubeExplorePicker(
                    selection: store.exploreCategory,
                    categories: YouTubeExploreCategory.allCases,
                    onSelect: selectCategory
                )
            }
            ScrollView {
                VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
                    if store.section == .search {
                        YouTubeSearchAuxiliaryView(
                            suggestions: store.suggestions,
                            history: store.searchQuery.isEmpty ? localData.searchHistory : [],
                            suggestionsUnavailable: store.suggestionsUnavailable,
                            onSelect: selectSuggestion,
                            onClearHistory: clearSearchHistory
                        )
                    }
                    if store.section == .home {
                        YouTubeRoadmapHomeView(
                            store: store,
                            onOpen: open,
                            onOpenItem: openItem,
                            onExplore: { selectSection(.explore) },
                            onSearch: { selectSection(.search) },
                            focusNamespace: scope
                        )
                    } else {
                        YouTubeBrowserContentView(
                            store: store,
                            onOpen: open,
                            onOpenItem: openItem,
                            presentation: .roadmap
                        )
                    }
                }
            }
            .scrollIndicators(.hidden)
            .prefersDefaultFocus(store.section != .search, in: scope)
        }
        .pagePadding()
        .padding(.top, Theme.pageTopInset)
        .navigationTitle(L("YouTube"))
        .focusScope(scope)
        .task(id: isActive) {
            guard isActive else { return }
            await localData.load()
        }
        .task(id: "\(store.section.rawValue)-\(isActive)") {
            guard isActive else { return }
            await store.loadCurrent()
        }
        .task(id: store.exploreCategory) {
            guard isActive, store.section == .explore else { return }
            await store.loadExplore()
        }
        .task(id: "\(searchText)-\(isActive)") {
            guard isActive, store.section == .search else { return }
            await store.updateSuggestions(for: searchText)
        }
        .onChange(of: searchText) { _, newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               store.section == .search {
                store.clearSearch()
            }
        }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
        .fullScreenCover(item: $collectionItem) { item in
            YouTubeCollectionView(item: item)
        }
        .youTubeRoadmapItemMenu(
            play: play,
            openChannel: openCollection,
            showInfo: openInfo,
            removeWatchLater: { videoID in self.removeWatchLater(videoID) }
        )
        .playFlow($choice)
    }

    private func selectSection(_ section: YouTubeBrowserSection) {
        store.select(section)
    }

    private func selectCategory(_ category: YouTubeExploreCategory) {
        store.select(category)
    }

    private func submitSearch() {
        store.search(searchText)
    }

    private func selectSuggestion(_ query: String) {
        searchText = query
        store.search(query)
    }

    private func clearSearch() {
        searchText = ""
        store.clearSearch()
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
