import EnglobeDCore
import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class YouTubeStore {
    private(set) var section: YouTubeBrowserSection = .home
    private var rawHomePage: YouTubeDiscoveryPage?
    private(set) var homePhase: YouTubeLoadPhase = .idle
    private(set) var exploreCategory: YouTubeExploreCategory = .popular
    private var rawExplorePage: YouTubeDiscoveryPage?
    private(set) var explorePhase: YouTubeLoadPhase = .idle
    private var rawSearchPage: YouTubeDiscoveryPage?
    private(set) var searchPhase: YouTubeLoadPhase = .idle
    private(set) var searchQuery = ""
    private(set) var searchFilter: YouTubeSearchFilter = .all
    private(set) var suggestions: [String] = []
    private(set) var suggestionsUnavailable = false
    private(set) var isLoadingMore = false
    private(set) var paginationError: String?

    private let client: YouTubeDiscoveryClient
    private let suggestionClient: YouTubeSearchSuggestionClient
    private let center: YouTubeLocalDataCenter
    private var loadedExploreCategory: YouTubeExploreCategory?
    private let searchDebouncer = SearchDebouncer()
    private let suggestionDebouncer = SearchDebouncer()
    private var searchToken: SearchDebounceToken?
    private var suggestionQuery = ""

    init(
        client: YouTubeDiscoveryClient = YouTubeDiscoveryClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider,
            popularTitle: L("Popular")
        ),
        suggestionClient: YouTubeSearchSuggestionClient = YouTubeSearchSuggestionClient(),
        center: YouTubeLocalDataCenter = .shared
    ) {
        self.client = client
        self.suggestionClient = suggestionClient
        self.center = center
    }

    var homePage: YouTubeDiscoveryPage? {
        rawHomePage.map {
            YouTubeLocalContentFilterPolicy.visible($0, filters: center.contentFilters)
        }
    }

    var explorePage: YouTubeDiscoveryPage? {
        rawExplorePage.map {
            YouTubeLocalContentFilterPolicy.visible($0, filters: center.contentFilters)
        }
    }

    var searchPage: YouTubeDiscoveryPage? {
        rawSearchPage.map {
            YouTubeLocalContentFilterPolicy.visible($0, filters: center.contentFilters)
        }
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
            cancelSuggestions()
            suggestionQuery = ""
            suggestions = []
        }
    }

    func select(_ category: YouTubeExploreCategory) {
        guard category != exploreCategory else { return }
        exploreCategory = category
        rawExplorePage = nil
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
        if !refresh, rawHomePage != nil { return }
        homePhase = .loading
        paginationError = nil
        await center.load()
        do {
            let page = try await client.homePage()
            guard !Task.isCancelled else { return }
            rawHomePage = page
            homePhase = .loaded
        } catch is CancellationError {
            if rawHomePage == nil { homePhase = .idle }
        } catch let error as YouTubeError where error == .cancelled {
            if rawHomePage == nil { homePhase = .idle }
        } catch {
            guard !Task.isCancelled else { return }
            homePhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }

    func loadExplore(refresh: Bool = false) async {
        let category = exploreCategory
        if case .loading = explorePhase, loadedExploreCategory == category { return }
        if !refresh, loadedExploreCategory == category, rawExplorePage != nil { return }
        explorePhase = .loading
        paginationError = nil
        await center.load()
        do {
            let page = try await client.explore(category)
            guard !Task.isCancelled, exploreCategory == category else { return }
            rawExplorePage = page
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
        searchDebouncer.cancel()
        cancelSuggestions()
        searchQuery = normalized
        section = .search
        paginationError = nil
        suggestions = []
        suggestionQuery = ""
        guard !normalized.isEmpty else {
            searchToken = nil
            rawSearchPage = nil
            searchPhase = .idle
            return
        }
        rawSearchPage = nil
        searchPhase = .loading
        let filter = searchFilter
        searchToken = searchDebouncer.schedule(after: .zero) { [weak self] token in
            await self?.performSearch(normalized, filter: filter, token: token)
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

    func updateSuggestions(for query: String) {
        let normalized = YouTubeSearchQuery.normalized(query) ?? ""
        suggestionQuery = normalized
        suggestions = []
        suggestionsUnavailable = false
        guard section == .search, !normalized.isEmpty else {
            suggestionDebouncer.cancel()
            return
        }
        suggestionDebouncer.schedule(after: .milliseconds(300)) { [weak self] token in
            await self?.performSuggestions(normalized, token: token)
        }
    }

    func cancelSuggestions() {
        suggestionDebouncer.cancel()
    }

    func clearSearch() {
        searchDebouncer.cancel()
        cancelSuggestions()
        searchToken = nil
        searchQuery = ""
        suggestionQuery = ""
        rawSearchPage = nil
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
        let targetSearchToken = searchToken
        let continuation: String?
        switch targetSection {
        case .home: continuation = rawHomePage?.nextContinuation
        case .explore: continuation = rawExplorePage?.nextContinuation
        case .search: continuation = rawSearchPage?.nextContinuation
        case .subscriptions, .library: continuation = nil
        }
        guard let continuation else { return }
        isLoadingMore = true
        await center.load()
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
                rawHomePage = rawHomePage?.appending(newPage)
            case .explore:
                guard exploreCategory == targetCategory else { return }
                rawExplorePage = rawExplorePage?.appending(newPage)
            case .search:
                guard let targetSearchToken,
                      searchDebouncer.isCurrent(targetSearchToken),
                      searchQuery == targetQuery,
                      searchFilter == targetFilter else { return }
                rawSearchPage = rawSearchPage?.appending(newPage)
            case .subscriptions, .library:
                break
            }
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled, section == targetSection else { return }
            if targetSection == .search {
                guard let targetSearchToken, searchDebouncer.isCurrent(targetSearchToken) else { return }
            }
            paginationError = YouTubeDiscoveryErrorMessage.text(for: error)
        }
    }

    private func performSuggestions(_ query: String, token: SearchDebounceToken) async {
        do {
            let values = try await suggestionClient.suggestions(for: query)
            guard !Task.isCancelled,
                  section == .search,
                  suggestionDebouncer.isCurrent(token),
                  suggestionQuery == query else { return }
            suggestions = values
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled,
                  section == .search,
                  suggestionDebouncer.isCurrent(token),
                  suggestionQuery == query else { return }
            suggestionsUnavailable = true
        }
    }

    private func performSearch(
        _ query: String,
        filter: YouTubeSearchFilter,
        token: SearchDebounceToken
    ) async {
        await center.load()
        guard !Task.isCancelled,
              searchDebouncer.isCurrent(token),
              searchQuery == query,
              searchFilter == filter else { return }
        do {
            let page = try await client.searchPage(query, filter: filter)
            guard !Task.isCancelled,
                  searchDebouncer.isCurrent(token),
                  searchQuery == query,
                  searchFilter == filter else { return }
            rawSearchPage = page
            searchPhase = .loaded
        } catch is CancellationError {
            guard searchDebouncer.isCurrent(token), searchQuery == query, searchFilter == filter else { return }
            searchPhase = .idle
        } catch let error as YouTubeError where error == .cancelled {
            guard searchDebouncer.isCurrent(token), searchQuery == query, searchFilter == filter else { return }
            searchPhase = .idle
        } catch {
            guard !Task.isCancelled,
                  searchDebouncer.isCurrent(token),
                  searchQuery == query,
                  searchFilter == filter else { return }
            searchPhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }
}
