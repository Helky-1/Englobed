import Foundation
import Observation
import YouTubeKit

@Observable
@MainActor
final class YouTubeStore {
    private(set) var section: YouTubeBrowserSection = .home
    private(set) var homePage: YouTubeDiscoveryPage?
    private(set) var homePhase: YouTubeLoadPhase = .idle
    private(set) var exploreCategory: YouTubeExploreCategory = .popular
    private(set) var explorePage: YouTubeDiscoveryPage?
    private(set) var explorePhase: YouTubeLoadPhase = .idle
    private(set) var searchPage: YouTubeDiscoveryPage?
    private(set) var searchPhase: YouTubeLoadPhase = .idle
    private(set) var searchQuery = ""
    private(set) var searchFilter: YouTubeSearchFilter = .all
    private(set) var suggestions: [String] = []
    private(set) var suggestionsUnavailable = false
    private(set) var isLoadingMore = false
    private(set) var paginationError: String?

    private let client: YouTubeDiscoveryClient
    private let suggestionClient: YouTubeSearchSuggestionClient
    private var loadedExploreCategory: YouTubeExploreCategory?
    private var searchTask: Task<Void, Never>?
    private var searchGeneration = 0
    private var suggestionQuery = ""

    init(
        client: YouTubeDiscoveryClient = YouTubeDiscoveryClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider,
            popularTitle: L("Popular")
        ),
        suggestionClient: YouTubeSearchSuggestionClient = YouTubeSearchSuggestionClient()
    ) {
        self.client = client
        self.suggestionClient = suggestionClient
    }

    var currentPage: YouTubeDiscoveryPage? {
        switch section {
        case .home: return homePage
        case .explore: return explorePage
        case .search: return searchPage
        case .subscriptions, .library: return nil
        }
    }

    var currentPhase: YouTubeLoadPhase {
        switch section {
        case .home: return homePhase
        case .explore: return explorePhase
        case .search: return searchPhase
        case .subscriptions, .library: return .idle
        }
    }

    func select(_ section: YouTubeBrowserSection) {
        self.section = section
        paginationError = nil
        if section != .search {
            suggestionQuery = ""
            suggestions = []
        }
    }

    func select(_ category: YouTubeExploreCategory) {
        guard category != exploreCategory else { return }
        exploreCategory = category
        explorePage = nil
        explorePhase = .idle
        loadedExploreCategory = nil
        paginationError = nil
    }

    func selectSearchFilter(_ filter: YouTubeSearchFilter) {
        guard filter != searchFilter else { return }
        searchFilter = filter
        guard !searchQuery.isEmpty else { return }
        search(searchQuery, recordHistory: false)
    }

    func loadCurrent() async {
        switch section {
        case .home: await loadHome()
        case .explore: await loadExplore()
        case .search, .subscriptions, .library: break
        }
    }

    func loadHome(refresh: Bool = false) async {
        if case .loading = homePhase { return }
        if !refresh, homePage != nil { return }
        homePhase = .loading
        paginationError = nil
        do {
            let page = try await client.homePage()
            guard !Task.isCancelled else { return }
            homePage = page
            homePhase = .loaded
        } catch is CancellationError {
            if homePage == nil { homePhase = .idle }
        } catch let error as YouTubeError where error == .cancelled {
            if homePage == nil { homePhase = .idle }
        } catch {
            guard !Task.isCancelled else { return }
            homePhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }

    func loadExplore(refresh: Bool = false) async {
        let category = exploreCategory
        if case .loading = explorePhase, loadedExploreCategory == category { return }
        if !refresh, loadedExploreCategory == category, explorePage != nil { return }
        explorePhase = .loading
        paginationError = nil
        do {
            let page = try await client.explore(category)
            guard !Task.isCancelled, exploreCategory == category else { return }
            explorePage = page
            loadedExploreCategory = category
            explorePhase = .loaded
        } catch is CancellationError {
            if loadedExploreCategory != category { explorePhase = .idle }
        } catch let error as YouTubeError where error == .cancelled {
            if loadedExploreCategory != category { explorePhase = .idle }
        } catch {
            guard !Task.isCancelled, exploreCategory == category else { return }
            explorePhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }

    func search(_ query: String, recordHistory: Bool = true) {
        let normalized = YouTubeSearchQuery.normalized(query) ?? ""
        searchGeneration &+= 1
        let generation = searchGeneration
        searchTask?.cancel()
        searchQuery = normalized
        section = .search
        paginationError = nil
        suggestions = []
        suggestionQuery = ""
        guard !normalized.isEmpty else {
            searchPage = nil
            searchPhase = .idle
            return
        }
        searchPage = nil
        searchPhase = .loading
        let filter = searchFilter
        searchTask = Task { [weak self] in
            await self?.performSearch(normalized, filter: filter, generation: generation)
        }
        if recordHistory {
            Task { @MainActor in
                let center = YouTubeLocalDataCenter.shared
                await center.load()
                guard !Task.isCancelled else { return }
                _ = center.remember(search: normalized)
            }
        }
    }

    func updateSuggestions(for query: String) async {
        let normalized = YouTubeSearchQuery.normalized(query) ?? ""
        suggestionQuery = normalized
        suggestions = []
        suggestionsUnavailable = false
        guard section == .search, !normalized.isEmpty else { return }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let values = try await suggestionClient.suggestions(for: normalized)
            guard !Task.isCancelled, section == .search, suggestionQuery == normalized else { return }
            suggestions = values
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled, suggestionQuery == normalized else { return }
            suggestionsUnavailable = true
        }
    }

    func clearSearch() {
        searchGeneration &+= 1
        searchTask?.cancel()
        searchQuery = ""
        suggestionQuery = ""
        searchPage = nil
        searchPhase = .idle
        suggestions = []
        suggestionsUnavailable = false
        paginationError = nil
    }

    func retry() async {
        switch section {
        case .home: await loadHome(refresh: true)
        case .explore: await loadExplore(refresh: true)
        case .search: search(searchQuery, recordHistory: false)
        case .subscriptions, .library: break
        }
    }

    func loadMore() async {
        guard !isLoadingMore else { return }
        let targetSection = section
        let targetCategory = exploreCategory
        let targetQuery = searchQuery
        let targetFilter = searchFilter
        let targetSearchGeneration = searchGeneration
        let continuation: String?
        switch targetSection {
        case .home: continuation = homePage?.nextContinuation
        case .explore: continuation = explorePage?.nextContinuation
        case .search: continuation = searchPage?.nextContinuation
        case .subscriptions, .library: continuation = nil
        }
        guard let continuation else { return }
        isLoadingMore = true
        paginationError = nil
        defer { isLoadingMore = false }
        do {
            let newPage: YouTubeDiscoveryPage
            switch targetSection {
            case .home:
                newPage = try await client.homePage(continuation: continuation)
            case .explore:
                newPage = try await client.explore(targetCategory, continuation: continuation)
            case .search:
                newPage = try await client.searchPage(
                    targetQuery,
                    continuation: continuation,
                    filter: targetFilter
                )
            case .subscriptions, .library:
                return
            }
            guard !Task.isCancelled, section == targetSection else { return }
            switch targetSection {
            case .home:
                homePage = homePage?.appending(newPage)
            case .explore:
                guard exploreCategory == targetCategory else { return }
                explorePage = explorePage?.appending(newPage)
            case .search:
                guard searchGeneration == targetSearchGeneration,
                      searchQuery == targetQuery,
                      searchFilter == targetFilter else { return }
                searchPage = searchPage?.appending(newPage)
            case .subscriptions, .library:
                break
            }
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled, section == targetSection else { return }
            if targetSection == .search, searchGeneration != targetSearchGeneration { return }
            paginationError = YouTubeDiscoveryErrorMessage.text(for: error)
        }
    }

    private func performSearch(
        _ query: String,
        filter: YouTubeSearchFilter,
        generation: Int
    ) async {
        do {
            let page = try await client.searchPage(query, filter: filter)
            guard !Task.isCancelled,
                  generation == searchGeneration,
                  searchQuery == query,
                  searchFilter == filter else { return }
            searchPage = page
            searchPhase = .loaded
        } catch is CancellationError {
            guard generation == searchGeneration, searchQuery == query, searchFilter == filter else { return }
            searchPhase = .idle
        } catch let error as YouTubeError where error == .cancelled {
            guard generation == searchGeneration, searchQuery == query, searchFilter == filter else { return }
            searchPhase = .idle
        } catch {
            guard !Task.isCancelled,
                  generation == searchGeneration,
                  searchQuery == query,
                  searchFilter == filter else { return }
            searchPhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }
}
