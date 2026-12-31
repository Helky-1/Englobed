import EnglobeDCore
import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

/// État du navigateur YouTube Music (mode invité) : accueil, explorer, recherche,
/// pages de collection et files d'attente. Toute la logique réseau passe par
/// `YouTubeMusicKit` ; la lecture passe par le `PlayFlow` existant (closure `onPlay`).
@Observable
@MainActor
final class MusicStore {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

#if DEBUG
    enum PreviewState {
        case loading
        case content
        case empty
        case error
    }
#endif

    /// Section affichée par la page Music.
    enum Section: String, CaseIterable {
        case home, explore, search, favorites
    }

    private(set) var section: Section = .home

    // MARK: Accueil / Explorer

    private(set) var homeShelves: [MusicShelf] = []
    private(set) var homePhase: Phase = .idle
    private var homeGeneration = 0
    private var exploreGeneration = 0
    private(set) var exploreShelves: [MusicShelf] = []
    private(set) var moods: [MusicMoodGenre] = []
    private(set) var newReleaseShelves: [MusicShelf] = []
    private(set) var chartShelves: [MusicShelf] = []
    private(set) var explorePhase: Phase = .idle
    private(set) var exploreErrors: [MusicError] = []
    private(set) var exploreIsEmpty = true

    // MARK: Recherche

    private(set) var searchQuery = ""
    private(set) var searchFilter: MusicSearchFilter = .all
    private(set) var searchPage: MusicSearchPage?
    private(set) var searchPhase: Phase = .idle
    private let searchDebouncer = SearchDebouncer()

    // MARK: Collection ouverte (album / playlist / artiste / mix)

    private(set) var collectionPage: MusicCollectionPage?
    private(set) var collectionPhase: Phase = .idle
    private var collectionGeneration = 0
    private var radioGeneration = 0

    // MARK: Paroles

    private(set) var lyrics: MusicLyrics?
    private(set) var lyricsPhase: Phase = .idle
    private(set) var lyricsSongTitle: String?
    private(set) var lyricsCandidates: [LrcLibSearchResult] = []
    private(set) var lyricsOffset: TimeInterval = 0
    private var unadjustedLyrics: MusicLyrics?
    private var lyricsGeneration = 0

    let client: YouTubeMusicClient
    let lyricsClient: LrcLibClient
    let isPreview: Bool

    init(
        client: YouTubeMusicClient = YouTubeMusicClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider,
            configurationStore: YouTubeMusicConfigurationStore()
        ),
        lyricsClient: LrcLibClient = LrcLibClient(cache: .shared)
    ) {
        self.client = client
        self.lyricsClient = lyricsClient
        isPreview = false
    }

#if DEBUG
    init(previewState: PreviewState) {
        let http = MusicPreviewHTTP()
        client = YouTubeMusicClient(http: http, clientVersion: "preview")
        lyricsClient = LrcLibClient(http: http)
        isPreview = true
        switch previewState {
        case .loading:
            homePhase = .loading
            collectionPhase = .loading
        case .content:
            homePhase = .loaded
            homeShelves = [MusicPreviewData.shelf]
            collectionPhase = .loaded
            collectionPage = MusicPreviewData.collectionPage
        case .empty:
            homePhase = .loaded
            collectionPhase = .loaded
            collectionPage = MusicPreviewData.emptyCollectionPage
        case .error:
            homePhase = .failed(L("YouTube Music is unavailable. Try again later."))
            collectionPhase = .failed(L("Unable to load this collection."))
        }
    }
#endif

    func select(_ section: Section) {
        self.section = section
    }

    // MARK: - Chargements

    func loadHome(refresh: Bool = false) async {
        guard !isPreview else { return }
        if !refresh {
            guard homePhase != .loading else { return }
            if case .loaded = homePhase { return }
        }
        homeGeneration += 1
        let generation = homeGeneration
        homePhase = .loading
        do {
            let shelves = try await client.home()
            guard generation == homeGeneration, !Task.isCancelled else { return }
            homeShelves = shelves
            homePhase = .loaded
        } catch is CancellationError {
            guard generation == homeGeneration else { return }
            homePhase = .idle
        } catch {
            guard generation == homeGeneration, !Task.isCancelled else { return }
            homePhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func loadExplore(refresh: Bool = false) async {
        guard !isPreview else { return }
        if !refresh {
            guard explorePhase != .loading else { return }
            if case .loaded = explorePhase { return }
        }
        exploreGeneration += 1
        let generation = exploreGeneration
        explorePhase = .loading
        exploreErrors = []
        do {
            let page = try await client.explorePage()
            guard generation == exploreGeneration, !Task.isCancelled else { return }
            exploreShelves = page.shelves
            moods = page.moods
            newReleaseShelves = page.newReleases
            chartShelves = page.charts
            exploreErrors = page.errors
            exploreIsEmpty = page.isEmpty
            explorePhase = .loaded
        } catch is CancellationError {
            guard generation == exploreGeneration else { return }
            explorePhase = .idle
        } catch let error as MusicError where error == .cancelled {
            guard generation == exploreGeneration else { return }
            explorePhase = .idle
        } catch {
            guard generation == exploreGeneration, !Task.isCancelled else { return }
            explorePhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func retryExplore() async {
        await loadExplore(refresh: true)
    }

    func refresh() async {
        switch section {
        case .home: await loadHome(refresh: true)
        case .explore: await loadExplore(refresh: true)
        case .search: search(searchQuery)
        case .favorites: break
        }
    }

    /// Recherche avec debounce : chaque frappe annule la précédente.
    func search(_ query: String) {
        guard !isPreview else { return }
        searchQuery = query
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filter = searchFilter
        guard !trimmed.isEmpty else {
            searchDebouncer.cancel()
            searchPage = nil
            searchPhase = .idle
            return
        }
        searchPhase = .loading
        searchDebouncer.schedule(after: .milliseconds(350)) { [weak self] token in
            await self?.runSearch(trimmed, filter: filter, token: token)
        }
    }

    func setFilter(_ filter: MusicSearchFilter) {
        guard !isPreview else { return }
        searchFilter = filter
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchDebouncer.cancel()
            return
        }
        searchDebouncer.schedule(after: .zero) { [weak self] token in
            await self?.runSearch(trimmed, filter: filter, token: token)
        }
    }

    func cancelSearch() {
        searchDebouncer.cancel()
        searchPhase = .idle
    }

    private func runSearch(
        _ query: String,
        filter: MusicSearchFilter,
        token: SearchDebounceToken
    ) async {
        guard isCurrentSearch(token, query: query, filter: filter) else { return }
        searchPhase = .loading
        do {
            let page = try await client.search(query, filter: filter)
            guard isCurrentSearch(token, query: query, filter: filter), !Task.isCancelled else { return }
            searchPage = page
            searchPhase = .loaded
        } catch is CancellationError {
            guard isCurrentSearch(token, query: query, filter: filter) else { return }
            searchPhase = .idle
        } catch let error as MusicError where error == .cancelled {
            guard isCurrentSearch(token, query: query, filter: filter) else { return }
            searchPhase = .idle
        } catch {
            guard isCurrentSearch(token, query: query, filter: filter), !Task.isCancelled else { return }
            searchPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    private func isCurrentSearch(
        _ token: SearchDebounceToken,
        query: String,
        filter: MusicSearchFilter
    ) -> Bool {
        searchDebouncer.isCurrent(token)
            && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) == query
            && searchFilter == filter
    }

    func openCollection(_ ref: MusicCollectionRef) async {
        guard !isPreview else { return }
        collectionGeneration += 1
        let generation = collectionGeneration
        collectionPhase = .loading
        collectionPage = nil
        do {
            let page = try await client.collection(ref.collection)
            guard generation == collectionGeneration, !Task.isCancelled else { return }
            collectionPage = page
            collectionPhase = .loaded
        } catch is CancellationError {
            guard generation == collectionGeneration else { return }
            collectionPhase = .idle
        } catch {
            guard generation == collectionGeneration, !Task.isCancelled else { return }
            collectionPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    /// File « radio » d'un titre (RDAMVM) : ce que YouTube Music jouerait ensuite.
    func radioPage(for song: MusicSong) async -> MusicWatchQueuePage? {
        guard !isPreview else { return nil }
        radioGeneration += 1
        let generation = radioGeneration
        do {
            let page = try await client.watchQueuePage(videoID: song.videoID)
            return generation == radioGeneration && !Task.isCancelled ? page : nil
        } catch {
            guard generation == radioGeneration else { return nil }
            AppLog.warn("music", "radio failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// File d'une playlist / d'un mix (watchPlaylistEndpoint).
    func radio(playlistID: String, params: String?) async -> [MusicSong] {
        guard !isPreview else { return [] }
        radioGeneration += 1
        let generation = radioGeneration
        do {
            let songs = try await client.watchQueue(playlistID: playlistID, params: params)
            return generation == radioGeneration && !Task.isCancelled ? songs : []
        } catch {
            guard generation == radioGeneration else { return [] }
            AppLog.warn("music", "playlist radio failed: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Paroles (LrcLib)

    func loadLyrics(for song: MusicSong, isEnabled: Bool) async {
        guard !isPreview else { return }
        lyricsGeneration += 1
        let generation = lyricsGeneration
        lyrics = nil
        unadjustedLyrics = nil
        lyricsCandidates = []
        lyricsOffset = 0
        guard YouTubeMusicPlaybackPolicy.shouldFetchLyrics(
            isMusicPlayback: true,
            isEnabled: isEnabled
        ) else {
            lyrics = nil
            lyricsSongTitle = song.title
            lyricsPhase = .failed(L("Lyrics are turned off in YouTube Music settings."))
            return
        }
        lyricsPhase = .loading
        lyrics = nil
        lyricsSongTitle = song.title
        do {
            let found = try await lyricsClient.lyrics(
                track: song.title,
                artist: song.artistsText,
                album: song.album,
                durationSeconds: song.durationSeconds
            )
            guard generation == lyricsGeneration, !Task.isCancelled else { return }
            unadjustedLyrics = found
            lyrics = found?.adjusted(offset: lyricsOffset)
            lyricsPhase = found == nil ? .failed(L("No lyrics found for this track.")) : .loaded
        } catch is CancellationError {
            guard generation == lyricsGeneration else { return }
            lyricsPhase = .idle
        } catch {
            guard generation == lyricsGeneration, !Task.isCancelled else { return }
            lyricsPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func searchLyrics(track: String, artist: String) async {
        guard !isPreview else { return }
        lyricsGeneration += 1
        let generation = lyricsGeneration
        let track = track.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        lyrics = nil
        unadjustedLyrics = nil
        lyricsCandidates = []
        lyricsOffset = 0
        lyricsSongTitle = track
        guard !track.isEmpty else {
            lyricsPhase = .failed(L("No lyrics found for this search."))
            return
        }
        lyricsPhase = .loading
        do {
            let results = try await lyricsClient.search(track: track, artist: artist)
            guard generation == lyricsGeneration, !Task.isCancelled else { return }
            lyricsCandidates = results
            lyricsPhase = results.isEmpty
                ? .failed(L("No lyrics found for this search."))
                : .loaded
        } catch is CancellationError {
            guard generation == lyricsGeneration else { return }
            lyricsPhase = .idle
        } catch {
            guard generation == lyricsGeneration, !Task.isCancelled else { return }
            lyricsPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func selectLyrics(_ candidate: LrcLibSearchResult) {
        lyricsGeneration += 1
        unadjustedLyrics = candidate.lyrics
        lyrics = candidate.lyrics.adjusted(offset: lyricsOffset)
        lyricsSongTitle = candidate.trackName
        lyricsCandidates = []
        lyricsPhase = .loaded
    }

    func adjustLyricsOffset(by delta: TimeInterval) {
        lyricsOffset = MusicLyricsOffsetPolicy.clamped(lyricsOffset + delta)
        lyrics = unadjustedLyrics?.adjusted(offset: lyricsOffset)
    }

    func clearLyrics() {
        lyricsGeneration += 1
        lyrics = nil
        unadjustedLyrics = nil
        lyricsCandidates = []
        lyricsOffset = 0
        lyricsPhase = .idle
        lyricsSongTitle = nil
    }

}
