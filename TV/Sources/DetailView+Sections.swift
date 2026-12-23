import EnglobeDCore
import StremioKit
import SwiftUI
import YouTubeKit

extension DetailView {
    // MARK: Seasons and episodes

    static let seasonPosterSize = CGSize(width: Theme.px(112), height: Theme.px(168))

    @ViewBuilder var seasonsSection: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            if seasons.count > 1 {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: Theme.px(12)) {
                        // Identité stable = `Item.id` saison (jamais l’URL poster : mutable / partageable).
                        ForEach(seasons) { candidate in
                            SeasonPosterPicker(
                                candidate: candidate,
                                selected: candidate.id == season?.id,
                                size: Self.seasonPosterSize,
                                progress: seasonProgressById[candidate.id],
                                onMarkSeason: { watched in
                                    Task { await setSeasonWatched(candidate, watched: watched) }
                                }
                            ) {
                                season = candidate
                                Task { await loadEpisodes() }
                            }
                        }
                    }
                    .pagePadding()
                    .padding(.vertical, Theme.px(6))
                }
                .edgeToEdge()
                .focusSection()
            } else if let only = seasons.first {
                SeasonPosterPicker(
                    candidate: only,
                    selected: true,
                    size: Self.seasonPosterSize,
                    progress: seasonProgressById[only.id],
                    onMarkSeason: { watched in
                        Task { await setSeasonWatched(only, watched: watched) }
                    }
                ) {
                    season = only
                    Task { await loadEpisodes() }
                }
                .pagePadding()
            }
            EpisodeRail(episodes: episodes, pendingFocus: $pendingEpisodeFocus) { episode in
                choice = VersionChoice(item: episode, startMs: episode.resumeMs)
            }
            .id(season?.id ?? "episodes")
            .transition(.opacity)
        }
        .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: season?.id)
    }

    // MARK: Cast

    @ViewBuilder var castSection: some View {
        let cast = Array((shown.people ?? []).filter { $0.type == "Actor" || $0.type == nil }.prefix(30))
        if !cast.isEmpty {
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                Text(L("Cast")).font(Theme.font(Theme.xl, .semibold))
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                        ForEach(cast) { person in
                            PersonCard(person: person, url: personImage(person))
                        }
                    }
                    .pagePadding()
                    .padding(.vertical, Theme.px(8))
                }
                .edgeToEdge()
            }
            .focusSection()
        }
    }

    func personImage(_ person: Person) -> URL? {
        nil
    }

    // MARK: Trailer

    /// Plays the title's first trailer: a YouTube one through the stream the app finds, as the web
    /// app's players do, any other by its address.
    func playTrailer() async {
        guard !findingTrailer, let trailers = shown.remoteTrailers else { return }
        findingTrailer = true
        defer { findingTrailer = false }
        var found: (url: String, language: String?, headers: [String: String], videoID: YouTubeVideoID?)?
        for candidate in trailers {
            guard !Task.isCancelled else { return }
            if let id = candidate.youTubeId, let videoID = YouTubeVideoID(id) {
                if let stream = await YouTube.resolve(id) {
                    found = (stream.url, stream.originalLanguage, stream.httpHeaders, videoID)
                }
            } else if let text = candidate.url, YouTubeURLParser.isYouTubeURL(text) {
                // A malformed YouTube reference is not a direct HTTP trailer.
                continue
            } else if let url = candidate.url, url.lowercased().hasPrefix("http") {
                found = (url, nil, [:], nil)
            }
            if found != nil { break }
        }
        guard !Task.isCancelled else { return }
        guard let found else {
            trailerFailed = true
            return
        }
        // The account's audio languages, with Original meaning the trailer's own.
        let chosen = prefs.languages(list: "AudioLanguages", one: "AudioLanguagePreference")
        var languages = chosen.compactMap { $0 == "OriginalLanguage" ? found.language : $0 }
        if languages.isEmpty, let original = found.language { languages = [original] }
        let request = PlayRequest(
            item: shown,
            source: MediaSource(
                id: "trailer",
                name: L("Trailer"),
                path: found.url,
                requiredHttpHeaders: found.headers.isEmpty ? nil : found.headers
            ),
            playSessionId: nil,
            startMs: nil,
            isTrailer: true,
            youtubeVideoID: found.videoID,
            audioLanguages: languages
        )
        musicPlayback.prepare(for: request)
        trailer = request
    }
}
