import Foundation
import YouTubeKit

/// Parsing défensif des réponses InnerTube de YouTube Music.
///
/// Les chemins exacts varient selon les endpoints et les versions du client web :
/// plutôt que des chemins figés, le parseur parcourt le JSON en profondeur et
/// reconnaît les renderers connus (`musicShelfRenderer`, `musicCarouselShelfRenderer`,
/// `musicResponsiveListItemRenderer`, `musicTwoRowItemRenderer`,
/// `playlistPanelVideoRenderer`, `musicNavigationButtonRenderer`), dans l'ordre
/// du document. Un renderer non reconnu est ignoré, jamais fatal.
public enum YouTubeMusicParser: Sendable {

    // MARK: - Rayons (home, explore, recherche, collection)

    /// Tous les rayons d'une réponse `browse` ou `search`, dans l'ordre du document.
    ///
    /// Les dictionnaires Swift n'itèrent pas dans l'ordre du document : l'extraction
    /// suit les chemins connus (onglets puis `sectionListRenderer.contents`, tableaux
    /// qui préservent l'ordre), avec repli en parcours profond si rien n'est trouvé.
    public static func shelves(from answer: [String: Any]) -> [MusicShelf] {
        var found: [MusicShelf] = []
        for tab in browseTabs(answer) {
            collectShelves(inTab: tab, into: &found)
        }
        if found.isEmpty {
            walk(answer) { node in
                if let renderer = node["musicShelfRenderer"] as? [String: Any],
                   let shelf = parseShelf(renderer, carousel: false) {
                    found.append(shelf)
                } else if let renderer = node["musicCarouselShelfRenderer"] as? [String: Any],
                          let shelf = parseShelf(renderer, carousel: true) {
                    found.append(shelf)
                }
            }
        }
        return found.filter { !$0.items.isEmpty }
    }

    /// Les onglets d'une réponse browse (`singleColumnBrowseResultsRenderer`)
    /// ou search (`tabbedSearchResultsRenderer`), dans l'ordre.
    private static func browseTabs(_ answer: [String: Any]) -> [[String: Any]] {
        guard let contents = answer["contents"] as? [String: Any] else { return [] }
        if let tabs = (contents["singleColumnBrowseResultsRenderer"] as? [String: Any])?["tabs"] as? [[String: Any]] {
            return tabs
        }
        if let tabs = (contents["tabbedSearchResultsRenderer"] as? [String: Any])?["tabs"] as? [[String: Any]] {
            return tabs
        }
        return []
    }

    private static func collectShelves(inTab tab: [String: Any], into found: inout [MusicShelf]) {
        guard let content = (tab["tabRenderer"] as? [String: Any])?["content"] as? [String: Any],
              let sectionList = content["sectionListRenderer"] as? [String: Any] else { return }
        collectShelves(inSectionList: sectionList, into: &found)
    }

    /// Rayons d'une sectionList : `contents` puis `continuationContents`, dans l'ordre.
    private static func collectShelves(inSectionList sectionList: [String: Any], into found: inout [MusicShelf]) {
        for content in sectionList["contents"] as? [[String: Any]] ?? [] {
            if let renderer = content["musicShelfRenderer"] as? [String: Any] {
                if let shelf = parseShelf(renderer, carousel: false) { found.append(shelf) }
            } else if let renderer = content["musicCarouselShelfRenderer"] as? [String: Any] {
                if let shelf = parseShelf(renderer, carousel: true) { found.append(shelf) }
            } else if let nested = content["sectionListRenderer"] as? [String: Any] {
                collectShelves(inSectionList: nested, into: &found)
            }
            if let continuation = (content["continuationContents"] as? [String: Any])?["sectionListContinuationRenderer"] as? [String: Any] {
                collectShelves(inSectionList: continuation, into: &found)
            }
        }
        if let continuation = (sectionList["continuationContents"] as? [String: Any])?["sectionListContinuationRenderer"] as? [String: Any] {
            collectShelves(inSectionList: continuation, into: &found)
        }
    }

    /// Catégories « humeurs & genres » (`musicNavigationButtonRenderer`).
    public static func moodGenres(from answer: [String: Any]) -> [MusicMoodGenre] {
        var found: [MusicMoodGenre] = []
        walk(answer) { node in
            guard let button = node["musicNavigationButtonRenderer"] as? [String: Any] else { return }
            let title = text(of: button["buttonText"]) ?? ""
            let endpoint = (button["clickCommand"] as? [String: Any])?["browseEndpoint"] as? [String: Any]
                ?? button["clickCommand"] as? [String: Any]
            guard let browseID = endpoint?["browseId"] as? String, !browseID.isEmpty, !title.isEmpty else { return }
            found.append(MusicMoodGenre(
                title: title,
                browseID: browseID,
                params: endpoint?["params"] as? String,
                thumbnailURL: nil
            ))
        }
        return found
    }

    // MARK: - File d'attente (endpoint `next`)

    /// Les titres de la file « watch » (radio RDAMVM, playlist, mix).
    public static func watchQueue(from answer: [String: Any]) -> [MusicSong] {
        var songs: [MusicSong] = []
        var seenPanel = false
        walk(answer) { node in
            guard let panel = node["playlistPanelRenderer"] as? [String: Any] else { return }
            seenPanel = true
            for content in panel["contents"] as? [[String: Any]] ?? [] {
                if let video = content["playlistPanelVideoRenderer"] as? [String: Any],
                   let song = parsePanelVideo(video) {
                    songs.append(song)
                } else if let item = content["musicResponsiveListItemRenderer"] as? [String: Any],
                          let song = parseResponsiveListItem(item) {
                    songs.append(song)
                } else if let item = content["musicTwoRowItemRenderer"] as? [String: Any],
                          case .song(let song)? = parseTwoRowItem(item) {
                    songs.append(song)
                }
            }
        }
        if songs.isEmpty, !seenPanel {
            // Certaines réponses `next` exposent la file en rayons classiques.
            songs = shelves(from: answer).flatMap { $0.songs }
        }
        // Dédoublonne par video ID en gardant l'ordre (le seed revient souvent en tête).
        var seen = Set<String>()
        return songs.filter { seen.insert($0.videoID.rawValue).inserted }
    }

    // MARK: - Page de collection (album, playlist, artiste)

    public static func collectionPage(from answer: [String: Any]) -> MusicCollectionPage {
        var title = ""
        var subtitle: String?
        var thumbnail: String?
        walk(answer) { node in
            guard title.isEmpty else { return }
            for key in ["musicDetailHeaderRenderer", "musicEditablePlaylistDetailHeaderRenderer",
                        "musicImmersiveHeaderRenderer", "musicResponsiveHeaderRenderer",
                        "musicVisualHeaderRenderer"] {
                guard let header = node[key] as? [String: Any] else { continue }
                title = firstText(in: header, key: "title") ?? ""
                subtitle = firstText(in: header, key: "subtitle") ?? firstText(in: header, key: "strapline")
                thumbnail = firstThumbnail(in: header)
                if !title.isEmpty { return }
            }
        }
        return MusicCollectionPage(
            title: title,
            subtitle: subtitle,
            thumbnailURL: thumbnail,
            shelves: shelves(from: answer)
        )
    }

    // MARK: - Renderers

    private static func parseShelf(_ renderer: [String: Any], carousel: Bool) -> MusicShelf? {
        let header = (renderer["header"] as? [String: Any])?[
            carousel ? "musicCarouselShelfBasicHeaderRenderer" : "musicShelfBasicHeaderRenderer"
        ] as? [String: Any]
        let title = text(of: header?["title"]) ?? ""
        let strapline = text(of: header?["strapline"])
        let contents = renderer["contents"] as? [[String: Any]] ?? []
        let items: [MusicShelfItem] = contents.compactMap { content in
            if let item = content["musicResponsiveListItemRenderer"] as? [String: Any] {
                return parseResponsiveListItem(item).map { .song($0) }
            }
            if let item = content["musicTwoRowItemRenderer"] as? [String: Any] {
                return parseTwoRowItem(item)
            }
            if let item = content["musicNavigationButtonRenderer"] as? [String: Any] {
                return parseNavigationButton(item).map { .collection($0) }
            }
            return nil
        }
        guard !items.isEmpty else { return nil }
        return MusicShelf(title: title, strapline: strapline, items: items)
    }

    /// `musicTwoRowItemRenderer` : carte de carrousel — collection (album, playlist,
    /// artiste, mix) ou titre quand l'endpoint principal est un `watchEndpoint`.
    private static func parseTwoRowItem(_ item: [String: Any]) -> MusicShelfItem? {
        let title = text(of: item["title"]) ?? ""
        guard !title.isEmpty else { return nil }
        let subtitle = text(of: item["subtitle"])
        let thumbnail = firstThumbnail(in: item)

        // Endpoint principal de la carte, puis celui du titre.
        let endpoints = [
            item["navigationEndpoint"] as? [String: Any],
            (item["title"] as? [String: Any]).flatMap {
                ($0["runs"] as? [[String: Any]])?.first?["navigationEndpoint"] as? [String: Any]
            },
        ].compactMap { $0 }

        for endpoint in endpoints {
            if let watch = endpoint["watchEndpoint"] as? [String: Any],
               let rawID = watch["videoId"] as? String,
               let videoID = YouTubeVideoID(rawID) {
                let artists = subtitle.map { splitArtists($0) } ?? []
                return .song(MusicSong(
                    videoID: videoID,
                    title: title,
                    artists: artists,
                    thumbnailURL: thumbnail
                ))
            }
        }
        for endpoint in endpoints {
            if let browse = endpoint["browseEndpoint"] as? [String: Any],
               let browseID = browse["browseId"] as? String, !browseID.isEmpty {
                return .collection(MusicCollection(
                    browseID: browseID,
                    title: title,
                    subtitle: subtitle,
                    kind: collectionKind(browseID: browseID, endpoint: browse),
                    thumbnailURL: thumbnail,
                    params: browse["params"] as? String
                ))
            }
            if let watchPlaylist = endpoint["watchPlaylistEndpoint"] as? [String: Any],
               let playlistID = watchPlaylist["playlistId"] as? String, !playlistID.isEmpty {
                return .collection(MusicCollection(
                    browseID: playlistID,
                    title: title,
                    subtitle: subtitle,
                    kind: .station,
                    thumbnailURL: thumbnail,
                    params: watchPlaylist["params"] as? String
                ))
            }
        }
        return nil
    }

    /// `musicResponsiveListItemRenderer` : ligne de liste — titre, artistes, album, durée.
    private static func parseResponsiveListItem(_ item: [String: Any]) -> MusicSong? {
        let flexColumns = item["flexColumns"] as? [[String: Any]] ?? []
        let columnRuns: [[[String: Any]]] = flexColumns.compactMap { column in
            (column["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"]
                .flatMap { ($0 as? [String: Any])?["runs"] as? [[String: Any]] }
        }
        let title = columnRuns.first.map { runsText($0) } ?? ""
        guard !title.isEmpty else { return nil }

        // video ID : playlistItemData, endpoint principal, ou endpoint du titre.
        var rawID = (item["playlistItemData"] as? [String: Any])?["videoId"] as? String
        if rawID == nil, let watch = (item["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any] {
            rawID = watch["videoId"] as? String
        }
        if rawID == nil, let firstRun = columnRuns.first?.first {
            rawID = ((firstRun["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String
        }
        guard let rawID, let videoID = YouTubeVideoID(rawID) else { return nil }

        // Colonnes secondaires : segments séparés par « • » → artistes, album, durée.
        var artists: [String] = []
        var artistIDs: [String] = []
        var album: String?
        var albumID: String?
        var duration: Int?
        for runs in columnRuns.dropFirst() {
            for segment in splitSegments(runs) {
                let segmentText = runsText(segment)
                guard !segmentText.isEmpty else { continue }
                if duration == nil, let parsed = parseDuration(segmentText) {
                    duration = parsed
                    continue
                }
                let browseIDs = segment.compactMap { run in
                    ((run["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])
                }
                if album == nil, browseIDs.contains(where: {
                    ($0["browseEndpointContextSupportedConfigs"] as? [String: Any])
                        .flatMap { ($0["browseEndpointContextMusicConfig"] as? [String: Any])?["pageType"] as? String }
                        .map { $0.contains("ALBUM") } ?? false
                }) {
                    album = segmentText
                    albumID = browseIDs.first?["browseId"] as? String
                    continue
                }
                if artists.isEmpty {
                    artists = splitArtists(segmentText)
                    artistIDs = browseIDs.compactMap { $0["browseId"] as? String }
                }
            }
        }

        return MusicSong(
            videoID: videoID,
            title: title,
            artists: artists,
            album: album,
            albumBrowseID: albumID,
            artistBrowseIDs: artistIDs,
            durationSeconds: duration,
            thumbnailURL: firstThumbnail(in: item)
        )
    }

    /// `playlistPanelVideoRenderer` : ligne de la file d'attente.
    private static func parsePanelVideo(_ video: [String: Any]) -> MusicSong? {
        var rawID = video["videoId"] as? String
        if rawID == nil {
            rawID = ((video["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String
        }
        guard let rawID, let videoID = YouTubeVideoID(rawID) else { return nil }
        let title = text(of: video["title"]) ?? ""
        guard !title.isEmpty else { return nil }

        let byline = video["longBylineText"] as? [String: Any] ?? video["shortBylineText"] as? [String: Any]
        let runs = (byline?["runs"] as? [[String: Any]]) ?? []
        var artists: [String] = []
        var album: String?
        for segment in splitSegments(runs) {
            let segmentText = runsText(segment)
            guard !segmentText.isEmpty else { continue }
            if album == nil, segmentText.contains("•") == false, artists.isEmpty {
                artists = splitArtists(segmentText)
            } else if album == nil {
                album = segmentText
            }
        }
        let duration = (video["lengthSeconds"] as? String).flatMap { Int($0) }

        return MusicSong(
            videoID: videoID,
            title: title,
            artists: artists,
            album: album,
            durationSeconds: duration,
            thumbnailURL: firstThumbnail(in: video)
        )
    }

    private static func parseNavigationButton(_ button: [String: Any]) -> MusicCollection? {
        let title = text(of: button["buttonText"]) ?? ""
        let endpoint = (button["clickCommand"] as? [String: Any])?["browseEndpoint"] as? [String: Any]
        guard let browseID = endpoint?["browseId"] as? String, !browseID.isEmpty, !title.isEmpty else { return nil }
        return MusicCollection(
            browseID: browseID,
            title: title,
            kind: collectionKind(browseID: browseID, endpoint: endpoint ?? [:]),
            params: endpoint?["params"] as? String
        )
    }

    // MARK: - Helpers

    /// Parcours en profondeur d'abord, dans l'ordre du document.
    private static func walk(_ node: Any, _ visit: ([String: Any]) -> Void) {
        if let dict = node as? [String: Any] {
            visit(dict)
            for value in dict.values {
                walk(value, visit)
            }
        } else if let array = node as? [Any] {
            for value in array {
                walk(value, visit)
            }
        }
    }

    /// Texte concaténé des `runs` d'un objet texte (`{"runs": [{"text": …}]}`),
    /// ou `simpleText`.
    private static func text(of object: Any?) -> String? {
        guard let dict = object as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String { return simple }
        guard let runs = dict["runs"] as? [[String: Any]] else { return nil }
        let joined = runsText(runs)
        return joined.isEmpty ? nil : joined
    }

    private static func runsText(_ runs: [[String: Any]]) -> String {
        runs.compactMap { $0["text"] as? String }.joined()
    }

    /// Premier texte trouvé pour une clé, en profondeur (en-têtes de collection).
    private static func firstText(in node: [String: Any], key: String) -> String? {
        var found: String?
        walk(node) { dict in
            if found == nil, let value = dict[key] {
                found = text(of: value)
            }
        }
        return found
    }

    /// Première vignette trouvée en profondeur (dernière déclinaison = meilleure résolution).
    private static func firstThumbnail(in node: [String: Any]) -> String? {
        var found: String?
        walk(node) { dict in
            if found == nil, let thumbnails = dict["thumbnails"] as? [[String: Any]] {
                found = thumbnails.last?["url"] as? String
            }
        }
        return found
    }

    /// Découpe des runs en segments séparés par les runs « • ».
    private static func splitSegments(_ runs: [[String: Any]]) -> [[[String: Any]]] {
        var segments: [[[String: Any]]] = []
        var current: [[String: Any]] = []
        for run in runs {
            let text = (run["text"] as? String) ?? ""
            if text.contains("•") {
                if !current.isEmpty { segments.append(current); current = [] }
            } else {
                current.append(run)
            }
        }
        if !current.isEmpty { segments.append(current) }
        return segments
    }

    /// « A, B » → ["A", "B"] (séparateurs virgule des runs artistes).
    private static func splitArtists(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// « 3:45 » → 225 ; « 1:02:03 » → 3723. Nil si ce n'est pas une durée.
    private static func parseDuration(_ text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2 || parts.count == 3,
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }
        if parts.count == 2 { return numbers[0] * 60 + numbers[1] }
        return numbers[0] * 3600 + numbers[1] * 60 + numbers[2]
    }

    /// Type de collection d'après le `pageType` de l'endpoint, sinon le préfixe du browse ID.
    private static func collectionKind(browseID: String, endpoint: [String: Any]) -> MusicCollectionKind {
        let pageType = (endpoint["browseEndpointContextSupportedConfigs"] as? [String: Any])
            .flatMap { ($0["browseEndpointContextMusicConfig"] as? [String: Any])?["pageType"] as? String }
        switch pageType {
        case let value? where value.contains("ALBUM"): return .album
        case let value? where value.contains("PLAYLIST"): return .playlist
        case let value? where value.contains("ARTIST"): return .artist
        default: break
        }
        if browseID.hasPrefix("VL") { return .playlist }
        if browseID.hasPrefix("UC") { return .artist }
        if browseID.hasPrefix("RD") { return .station }
        if browseID.hasPrefix("MPREb") { return .album }
        return .unknown
    }
}
