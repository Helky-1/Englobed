import SwiftUI
import YouTubeKit

struct YouTubeBrowserView: View {
    @State private var store = YouTubeStore()
    @State private var searchText = ""
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var scope

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(20)) {
            YouTubeSectionPicker(selection: store.section, onSelect: selectSection)
            if store.section == .search {
                YouTubeSearchBar(
                    text: $searchText,
                    isSearching: store.searchPhase == .loading,
                    onSubmit: submitSearch,
                    onClear: clearSearch
                )
            } else if store.section == .explore {
                YouTubeExplorePicker(selection: store.exploreCategory, onSelect: selectCategory)
            }
            YouTubeBrowserContentView(store: store, onOpen: open)
        }
        .pagePadding()
        .focusScope(scope)
        .task(id: "\(store.section.rawValue)-\(isActive)") {
            guard isActive else { return }
            await store.loadCurrent()
        }
        .task(id: store.exploreCategory) {
            guard isActive, store.section == .explore else { return }
            await store.loadExplore()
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

    private func clearSearch() {
        searchText = ""
        store.clearSearch()
    }

    private func open(_ item: YouTubeDiscoveryItem) {
        if let video = item.video {
            detailItem = YouTubeItemBridge.item(for: video)
        } else {
            collectionItem = item
        }
    }
}
