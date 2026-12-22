import SwiftUI
import YouTubeKit

struct YouTubeDiscoveryView: View {
    private enum Feed: String, CaseIterable, Hashable {
        case home
        case trending

        var title: String {
            switch self {
            case .home: return L("Home")
            case .trending: return L("Trending")
            }
        }
    }

    @State private var feed: Feed = .home
    @State private var feedItems: [YouTubeDiscoveryItem] = []
    @State private var isFeedLoading = false
    @State private var feedError: String?
    @State private var searchText = ""
    @State private var searchResults: [YouTubeDiscoveryItem] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var searchedQuery = ""
    @State private var searchError: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var detailItem: Item?
    @State private var collectionItem: YouTubeDiscoveryItem?
    @FocusState private var searchFocused: Bool

    private static let client = YouTubeDiscoveryClient()

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(20)) {
            Text(L("Discover"))
                .font(Theme.font(Theme.xl, .semibold))

            HStack(spacing: Theme.px(12)) {
                ForEach(Feed.allCases, id: \.self) { value in
                    Button(value.title) {
                        clearSearch()
                        feed = value
                    }
                    .buttonStyle(PrimaryPillStyle())
                    .opacity(feed == value ? 1 : 0.55)
                    .accessibilityAddTraits(feed == value ? .isSelected : AccessibilityTraits())
                }
            }
            .focusSection()

            HStack(spacing: Theme.px(12)) {
                TextField(L("Search YouTube"), text: $searchText)
                    .focused($searchFocused)
                    .onSubmit(startSearch)
                    .padding(.horizontal, Theme.px(16))
                    .frame(height: Theme.px(52))
                    .frame(maxWidth: .infinity)
                    .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.px(10))
                            .stroke(searchFocused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                    }
                    .accessibilityLabel(L("Search YouTube"))
                Button(L("Search"), action: startSearch)
                    .buttonStyle(PrimaryPillStyle())
                    .disabled(trimmedSearchQuery.isEmpty || isSearching)
                if hasSearched {
                    Button(L("Clear"), action: clearSearch)
                        .buttonStyle(SoftPillStyle())
                }
            }
            .focusSection()

            if hasSearched || isSearching {
                searchContent
            } else {
                feedContent
            }
        }
        .pagePadding()
        .task(id: feed) {
            await loadFeed()
        }
        .onChange(of: searchText) { _, newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                clearSearch()
            }
        }
        .onDisappear {
            searchTask?.cancel()
            isSearching = false
        }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
        .fullScreenCover(item: $collectionItem) { item in
            YouTubeCollectionView(item: item)
        }
    }

    private var feedContent: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            if isFeedLoading {
                ProgressView()
            }
            if let feedError {
                errorRow(feedError) {
                    Task { await loadFeed() }
                }
            }
            if !isFeedLoading, feedError == nil, feedItems.isEmpty {
                Text(L("No YouTube recommendations yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
            }
            ForEach(feedItems) { item in
                YouTubeDiscoveryRow(item: item) {
                    open(item)
                }
            }
        }
        .frame(maxWidth: Theme.px(1100), alignment: .leading)
        .focusSection()
    }

    private var searchContent: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            if isSearching {
                ProgressView()
            }
            if let searchError {
                errorRow(searchError, action: startSearch)
            }
            if hasSearched, !isSearching, searchError == nil, searchResults.isEmpty {
                Text(L("No results for “%@”.", searchedQuery))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
            }
            ForEach(searchResults) { item in
                YouTubeDiscoveryRow(item: item) {
                    open(item)
                }
            }
        }
        .frame(maxWidth: Theme.px(1100), alignment: .leading)
        .focusSection()
    }

    private func errorRow(_ message: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: Theme.px(16)) {
            Text(message)
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
            Button(L("Try again"), action: action)
                .buttonStyle(SoftPillStyle())
        }
    }

    private var trimmedSearchQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadFeed() async {
        isFeedLoading = true
        feedError = nil
        feedItems = []
        do {
            let items: [YouTubeDiscoveryItem]
            switch feed {
            case .home:
                items = try await Self.client.home()
            case .trending:
                items = try await Self.client.trending()
            }
            guard !Task.isCancelled else { return }
            feedItems = items
            isFeedLoading = false
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled else { return }
            feedError = YouTubeDiscoveryErrorMessage.text(for: error)
            isFeedLoading = false
        }
    }

    private func startSearch() {
        let query = trimmedSearchQuery
        guard !query.isEmpty else { return }
        searchTask?.cancel()
        searchFocused = false
        isSearching = true
        hasSearched = true
        searchedQuery = query
        searchError = nil
        searchResults = []
        searchTask = Task {
            await performSearch(query)
        }
    }

    private func performSearch(_ query: String) async {
        do {
            let results = try await Self.client.search(query)
            guard !Task.isCancelled else { return }
            searchResults = results
            isSearching = false
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled else { return }
            searchError = YouTubeDiscoveryErrorMessage.text(for: error)
            isSearching = false
        }
    }

    private func clearSearch() {
        searchTask?.cancel()
        searchText = ""
        searchResults = []
        isSearching = false
        hasSearched = false
        searchedQuery = ""
        searchError = nil
    }

    private func open(_ item: YouTubeDiscoveryItem) {
        if let video = item.video {
            detailItem = YouTubeItemBridge.item(for: video)
        } else {
            collectionItem = item
        }
    }
}
