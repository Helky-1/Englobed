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

    /// Section affichée par la page Music.
    enum Section: String, CaseIterable {
        case home, explore, search, favorites
    }

    private(set) var section: Section = .home

    // MARK: Accueil / Explorer

    private(set) var homeShelves: [MusicShelf] = []
    private(set) var homePhase: Phase = .idle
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
    private var searchTask: Task<Void, Never>?

    // MARK: Collection ouverte (album / playlist / artiste / mix)

    private(set) var collectionPage: MusicCollectionPage?
    private(set) var collectionPhase: Phase = .idle

    // MARK: Paroles

    private(set) var lyrics: MusicLyrics?
    private(set) var lyricsPhase: Phase = .idle
    private(set) var lyricsSongTitle: String?

    let client: YouTubeMusicClient
    let lyricsClient: LrcLibClient

    init(
        client: YouTubeMusicClient = YouTubeMusicClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider
        ),
        lyricsClient: LrcLibClient = LrcLibClient()
    ) {
        self.client = client
        self.lyricsClient = lyricsClient
    }

    func select(_ section: Section) {
        self.section = section
    }

    // MARK: - Chargements

    func loadHome() async {
        guard homePhase != .loading else { return }
        if case .loaded = homePhase { return }
        homePhase = .loading
        do {
            homeShelves = try await client.home()
            homePhase = .loaded
        } catch is CancellationError {
            homePhase = .idle
        } catch {
            homePhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func loadExplore() async {
        guard explorePhase != .loading else { return }
        if case .loaded = explorePhase { return }
        explorePhase = .loading
        exploreErrors = []
        do {
            let page = try await client.explorePage()
            exploreShelves = page.shelves
            moods = page.moods
            newReleaseShelves = page.newReleases
            chartShelves = page.charts
            exploreErrors = page.errors
            exploreIsEmpty = page.isEmpty
            explorePhase = .loaded
        } catch is CancellationError {
            explorePhase = .idle
        } catch let error as MusicError where error == .cancelled {
            explorePhase = .idle
        } catch {
            exploreShelves = []
            moods = []
            newReleaseShelves = []
            chartShelves = []
            exploreIsEmpty = true
            explorePhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func retryExplore() async {
        guard explorePhase != .loading else { return }
        explorePhase = .idle
        await loadExplore()
    }

    /// Recherche avec debounce : chaque frappe annule la précédente.
    func search(_ query: String) {
        searchQuery = query
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchPage = nil
            searchPhase = .idle
            return
        }
        searchPhase = .loading
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.runSearch(trimmed)
        }
    }

    func setFilter(_ filter: MusicSearchFilter) {
        searchFilter = filter
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            await self?.runSearch(trimmed)
        }
    }

    private func runSearch(_ query: String) async {
        searchPhase = .loading
        do {
            let page = try await client.search(query, filter: searchFilter)
            guard !Task.isCancelled else { return }
            searchPage = page
            searchPhase = .loaded
        } catch is CancellationError {
            searchPhase = .idle
        } catch {
            guard !Task.isCancelled else { return }
            searchPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func openCollection(_ ref: MusicCollectionRef) async {
        collectionPhase = .loading
        collectionPage = nil
        do {
            let page = try await client.collection(ref.collection)
            guard !Task.isCancelled else { return }
            collectionPage = page
            collectionPhase = .loaded
        } catch is CancellationError {
            collectionPhase = .idle
        } catch {
            collectionPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    /// File « radio » d'un titre (RDAMVM) : ce que YouTube Music jouerait ensuite.
    func radio(for song: MusicSong) async -> [MusicSong] {
        do {
            return try await client.watchQueue(videoID: song.videoID)
        } catch {
            AppLog.warn("music", "radio failed: \(error.localizedDescription)")
            return []
        }
    }

    /// File d'une playlist / d'un mix (watchPlaylistEndpoint).
    func radio(playlistID: String, params: String?) async -> [MusicSong] {
        do {
            return try await client.watchQueue(playlistID: playlistID, params: params)
        } catch {
            AppLog.warn("music", "playlist radio failed: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Paroles (LrcLib)

    func loadLyrics(for song: MusicSong, isEnabled: Bool) async {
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
            guard !Task.isCancelled else { return }
            lyrics = found
            lyricsPhase = found == nil ? .failed(L("No lyrics found for this track.")) : .loaded
        } catch is CancellationError {
            lyricsPhase = .idle
        } catch {
            lyricsPhase = .failed(MusicErrorMessage.text(for: error))
        }
    }

    func clearLyrics() {
        lyrics = nil
        lyricsPhase = .idle
        lyricsSongTitle = nil
    }
}
