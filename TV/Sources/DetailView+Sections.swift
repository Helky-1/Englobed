import EnglobeDCore
import StremioKit
import SwiftUI
import YouTubeKit

extension DetailView {
    @ViewBuilder func seasonsSection(onEpisodeFocus: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space32) {
            SectionHeader(L("Seasons"))
            if !seasons.isEmpty {
                SectionPills(
                    items: seasons.map { candidate in
                        SectionPills.Item(
                            id: candidate.id,
                            title: candidate.name ?? L("Season"),
                            accessibilityLabel: seasonAccessibilityLabel(candidate),
                            menuActions: seasonActions(candidate)
                        )
                    },
                    selectedID: season?.id,
                    showsSelectionCheckmark: false,
                    onSelect: { id in
                        guard let candidate = seasons.first(where: { $0.id == id }) else { return }
                        season = candidate
                        Task { await loadEpisodes() }
                    }
                )
                .padding(.vertical, EnglobedDesign.space8)
                .focusSection()
            }
            VStack(alignment: .leading, spacing: EnglobedDesign.space32) {
                SectionHeader(L("Episodes"))
                EpisodeRail(
                    episodes: episodes,
                    pendingFocus: $pendingEpisodeFocus,
                    onFocusChange: onEpisodeFocus
                ) { episode in
                    openPlayback(episode, startMs: episode.resumeMs)
                }
                .id(season?.id ?? "episodes")
                .transition(.opacity)
            }
        }
        .animation(
            EnglobedDesign.animation(reduceMotion: reduceMotion, duration: EnglobedDesign.fadeBase),
            value: season?.id
        )
    }

    private func seasonAccessibilityLabel(_ candidate: Item) -> String {
        let seasonLabel = candidate.name ?? L("Season")
        guard let progress = seasonProgressById[candidate.id], progress.total > 0, progress.watched > 0 else {
            return seasonLabel
        }
        if candidate.indexNumber == 0 {
            return L("Specials, %ld episodes watched of %ld", progress.watched, progress.total)
        }
        return L(
            "Season %ld, %ld episodes watched of %ld",
            candidate.indexNumber ?? 0,
            progress.watched,
            progress.total
        )
    }

    private func seasonActions(_ candidate: Item) -> [ActionMenu.Item] {
        guard let progress = seasonProgressById[candidate.id] else { return [] }
        var actions: [ActionMenu.Item] = []
        if !progress.isComplete {
            actions.append(
                ActionMenu.Item(
                    id: "watched",
                    title: L("Mark season watched"),
                    systemImage: "checkmark",
                    action: { Task { await setSeasonWatched(candidate, watched: true) } }
                )
            )
        }
        if progress.watched > 0 {
            actions.append(
                ActionMenu.Item(
                    id: "unwatched",
                    title: L("Mark season unwatched"),
                    systemImage: "eye.slash",
                    action: { Task { await setSeasonWatched(candidate, watched: false) } }
                )
            )
        }
        return actions
    }

    @ViewBuilder var castSection: some View {
        let cast = Array((shown.people ?? []).filter { $0.type == "Actor" || $0.type == nil }.prefix(15))
        if !cast.isEmpty {
            Shelf(
                title: L("Cast"),
                isEmpty: false,
                emptyMessage: L("Nothing here yet."),
                titleSpacing: EnglobedDesign.space32,
                verticalPadding: EnglobedDesign.space8,
                cardSpacing: EnglobedDesign.space48
            ) {
                ForEach(cast) { person in
                    PersonCard(person: person, url: personImage(person))
                }
            }
            .focusSection()
        }
    }

    func personImage(_ person: Person) -> URL? {
        guard let raw = person.primaryImageTag else { return nil }
        return URL(string: raw)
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
