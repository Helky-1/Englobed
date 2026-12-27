import SwiftUI
import YouTubeKit

struct YouTubeLegacyBrowserView: View {
    @State private var store = YouTubeStore()
    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var searchText = ""
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @State private var choice: VersionChoice?
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var scope

    var body: some View {
        VStack(alignment: .leading, spacing: YouTubeLayout.railSpacing) {
            YouTubeSectionPicker(selection: currentTab, onSelect: selectTab)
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
            } else if currentTab == .trends {
                YouTubeExplorePicker(
                    selection: store.exploreCategory,
                    categories: [.popular, .live, .sports, .shorts],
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
                    YouTubeBrowserContentView(
                        store: store,
                        onOpen: open,
                        onOpenItem: openItem
                    )
                }
            }
            .scrollIndicators(.hidden)
            .prefersDefaultFocus(store.section != .search, in: scope)
        }
        .pagePadding()
        .padding(.top, Theme.pageTopInset)
        .focusScope(scope)
        .task {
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
        .youTubeItemMenu(play: play, openChannel: openCollection, showInfo: openInfo)
        .playFlow($choice)
    }

    private var currentTab: YouTubeTab {
        switch store.section {
        case .home, .subscriptions: return .home
        case .search: return .search
        case .library: return .library
        case .explore:
            switch store.exploreCategory {
            case .popular: return .trends
            case .music: return .music
            case .gaming: return .gaming
            case .news: return .info
            case .live, .sports, .shorts: return .trends
            }
        }
    }

    private func selectTab(_ tab: YouTubeTab) {
        if let category = tab.exploreCategory {
            store.select(.explore)
            store.select(category)
            return
        }
        switch tab {
        case .home: store.select(.home)
        case .search: store.select(.search)
        case .library: store.select(.library)
        case .trends, .music, .gaming, .info: break
        }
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

    private func openInfo(_ item: Item) {
        detailItem = item
    }
}
