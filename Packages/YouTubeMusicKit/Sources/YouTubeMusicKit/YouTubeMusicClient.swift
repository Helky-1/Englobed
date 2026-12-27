import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import YouTubeKit

/// Client InnerTube « WEB_REMIX » de music.youtube.com, en mode invité.
///
/// Aucune credential OAuth : les endpoints `browse` / `search` / `next` répondents
/// anonymement. L'identité client est celle du player web de YouTube Music ; la
/// version est relue sur la coquille HTML du site quand possible (comme le fait
/// le client de référence), avec repli sur une version connue qui répond encore.
///
/// Le visitor data est memorisé entre les appels : YouTube le délivre dans
/// `responseContext.visitorData` et attend ensuite l'en-tête `X-Goog-Visitor-Id`.
public final class YouTubeMusicClient: @unchecked Sendable {
    public static let origin = "https://music.youtube.com"
    public static let base = "https://music.youtube.com/youtubei/v1"
    public static let clientName = "WEB_REMIX"
    public static let clientID = "67"
    /// Repli tant que la coquille HTML n'a pas été lue.
    public static let fallbackClientVersion = "1.20250101.01.00"
    public static let userAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    /// Browse IDs des pages publiques (invité).
    public enum Browse {
        public static let home = "FEmusic_home"
        public static let explore = "FEmusic_explore"
        public static let moodsAndGenres = "FEmusic_moods_and_genres"
        public static let newReleases = "FEmusic_new_releases"
        public static let charts = "FEmusic_charts"
    }

    private let http: any YouTubeHTTPPerforming
    private let clientVersion: String
    private let localeProvider: YouTubeInnerTubeLocaleProvider
    private let configurationStore: YouTubeMusicConfigurationStore?
    private let maximumResponseBytes: Int
    private let lock = NSLock()
    private var _visitorData: String?

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clientVersion: String = YouTubeMusicClient.fallbackClientVersion,
        localeProvider: @escaping YouTubeInnerTubeLocaleProvider = { .localFallback },
        configurationStore: YouTubeMusicConfigurationStore? = nil,
        maximumResponseBytes: Int = 8 * 1024 * 1024
    ) {
        self.http = http
        self.clientVersion = clientVersion
        self.localeProvider = localeProvider
        self.configurationStore = configurationStore
        self.maximumResponseBytes = max(1, maximumResponseBytes)
    }

    private var visitorData: String? {
        lock.lock(); defer { lock.unlock() }
        return _visitorData
    }

    private func rememberVisitorData(_ value: String?) {
        guard let value, !value.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        _visitorData = value
    }

    // MARK: - Endpoints

    /// Accueil invité : carrousels de mixes, playlists et albums.
    public func home() async throws -> [MusicShelf] {
        let answer = try await post("browse", body: ["browseId": Browse.home])
        return YouTubeMusicParser.shelves(from: answer)
    }

    /// Explorer : nouveautés, humeurs, charts côté invité.
    public func explore() async throws -> [MusicShelf] {
        let answer = try await post("browse", body: ["browseId": Browse.explore])
        return YouTubeMusicParser.shelves(from: answer)
    }

    public func explorePage() async throws -> MusicExplorePage {
        async let shelvesResult = capture { try await self.explore() }
        async let moodsResult = capture { try await self.moodsAndGenres() }
        async let releasesResult = capture { try await self.newReleases() }
        async let chartsResult = capture { try await self.charts() }

        let results = await (shelvesResult, moodsResult, releasesResult, chartsResult)
        try Task.checkCancellation()

        let errors = [
            results.0.failureError,
            results.1.failureError,
            results.2.failureError,
            results.3.failureError,
        ].compactMap { $0 }
        if errors.contains(.cancelled) { throw MusicError.cancelled }

        let successCount = [
            results.0.successValue != nil,
            results.1.successValue != nil,
            results.2.successValue != nil,
            results.3.successValue != nil,
        ].filter { $0 }.count
        guard successCount > 0 else { throw errors.first ?? MusicError.emptyFeed }

        return MusicExplorePage(
            shelves: results.0.successValue ?? [],
            moods: results.1.successValue ?? [],
            newReleases: results.2.successValue ?? [],
            charts: results.3.successValue ?? [],
            errors: errors
        )
    }

    /// Catégories « humeurs & genres » (boutons de navigation browse).
    public func moodsAndGenres() async throws -> [MusicMoodGenre] {
        let answer = try await post("browse", body: ["browseId": Browse.moodsAndGenres])
        return YouTubeMusicParser.moodGenres(from: answer)
    }

    /// Nouveaux albums et singles.
    public func newReleases() async throws -> [MusicShelf] {
        let answer = try await post("browse", body: ["browseId": Browse.newReleases])
        return YouTubeMusicParser.shelves(from: answer)
    }

    /// Charts (titres, artistes, playlists en tendance).
    public func charts() async throws -> [MusicShelf] {
        let answer = try await post("browse", body: ["browseId": Browse.charts])
        return YouTubeMusicParser.shelves(from: answer)
    }

    /// Recherche, éventuellement filtrée (titres, videos, albums, artistes, playlists).
    public func search(_ query: String, filter: MusicSearchFilter = .all) async throws -> MusicSearchPage {
        var body: [String: Any] = ["query": query]
        if let params = filter.params {
            body["params"] = params
        }
        let answer = try await post("search", body: body)
        return MusicSearchPage(shelves: YouTubeMusicParser.shelves(from: answer))
    }

    /// File d'attente « radio » d'un titre : ce que YouTube Music jouerait ensuite
    /// (`RDAMVM<videoId>`). Le premier item est souvent le titre lui-même.
    public func watchQueue(videoID: YouTubeVideoID) async throws -> [MusicSong] {
        let page = try await watchQueuePage(videoID: videoID)
        return page.songs
    }

    public func watchQueuePage(
        videoID: YouTubeVideoID,
        maximumSongs: Int = YouTubeMusicRadioPolicy.defaultMaximumSongs,
        maximumContinuationPages: Int = YouTubeMusicRadioPolicy.defaultMaximumContinuationPages
    ) async throws -> MusicWatchQueuePage {
        try await watchQueuePage(
            initialBody: [
                "videoId": videoID.rawValue,
                "playlistId": "RDAMVM" + videoID.rawValue,
                "isAudioOnly": true,
            ],
            maximumSongs: maximumSongs,
            maximumContinuationPages: maximumContinuationPages
        )
    }

    public func watchQueuePage(
        continuation: String,
        maximumSongs: Int = YouTubeMusicRadioPolicy.defaultMaximumSongs,
        maximumContinuationPages: Int = YouTubeMusicRadioPolicy.defaultMaximumContinuationPages
    ) async throws -> MusicWatchQueuePage {
        guard !continuation.isEmpty,
              continuation.count <= YouTubeMusicRadioPolicy.maximumTokenCharacters else {
            throw MusicError.invalidResponse
        }
        return try await watchQueuePage(
            initialBody: [
                "continuation": continuation,
                "isAudioOnly": true,
            ],
            maximumSongs: maximumSongs,
            maximumContinuationPages: maximumContinuationPages,
            initialSeenTokens: [continuation]
        )
    }

    /// File d'attente d'une playlist ou d'un mix (`watchPlaylistEndpoint`).
    public func watchQueue(playlistID: String, params: String? = nil) async throws -> [MusicSong] {
        let page = try await watchQueuePage(playlistID: playlistID, params: params)
        return page.songs
    }

    public func watchQueuePage(
        playlistID: String,
        params: String? = nil,
        maximumSongs: Int = YouTubeMusicRadioPolicy.defaultMaximumSongs,
        maximumContinuationPages: Int = YouTubeMusicRadioPolicy.defaultMaximumContinuationPages
    ) async throws -> MusicWatchQueuePage {
        var body: [String: Any] = [
            "playlistId": playlistID,
            "isAudioOnly": true,
        ]
        if let params { body["params"] = params }
        return try await watchQueuePage(
            initialBody: body,
            maximumSongs: maximumSongs,
            maximumContinuationPages: maximumContinuationPages
        )
    }

    private func watchQueuePage(
        initialBody: [String: Any],
        maximumSongs: Int,
        maximumContinuationPages: Int,
        initialSeenTokens: Set<String> = []
    ) async throws -> MusicWatchQueuePage {
        var answer = try await post("next", body: initialBody)
        let initial = YouTubeMusicParser.watchQueuePage(from: answer)
        var page = MusicWatchQueuePage(
            songs: Array(initial.songs.prefix(YouTubeMusicRadioPolicy.normalizedMaximumSongs(maximumSongs))),
            continuation: initial.continuation
        )
        var seenTokens = initialSeenTokens
        var pageCount = 0

        while YouTubeMusicRadioPolicy.shouldContinue(
            pageCount: pageCount,
            songCount: page.songs.count,
            maximumSongs: maximumSongs,
            maximumContinuationPages: maximumContinuationPages,
            token: page.continuation,
            seenTokens: seenTokens
        ) {
            guard let token = page.continuation else { break }
            _ = seenTokens.insert(token)
            answer = try await post("next", body: [
                "continuation": token,
                "isAudioOnly": true,
            ])
            let next = YouTubeMusicParser.watchQueuePage(from: answer)
            page = YouTubeMusicRadioPolicy.appending(page, next, maximumSongs: maximumSongs)
            pageCount += 1
            if next.songs.isEmpty {
                page.continuation = nil
                break
            }
        }
        if let token = page.continuation, seenTokens.contains(token) {
            page.continuation = nil
        }
        page.seenTokens = seenTokens
        return page
    }

    /// Page d'une collection (album `MPREb…`, playlist `VL…`, artiste) : en-tête + rayons.
    public func collection(browseID: String, params: String? = nil) async throws -> MusicCollectionPage {
        var body: [String: Any] = ["browseId": browseID]
        if let params { body["params"] = params }
        var answer = try await post("browse", body: body)
        var page = YouTubeMusicParser.collectionPage(from: answer)
        var seenContinuations = Set<String>()
        let followsContinuations = browseID.hasPrefix("VL") || browseID.hasPrefix("MPREb")
        while followsContinuations,
              let token = YouTubeMusicParser.collectionContinuation(from: answer),
              seenContinuations.insert(token).inserted {
            try Task.checkCancellation()
            answer = try await post("browse", body: ["continuation": token])
            page = page.appending(YouTubeMusicParser.collectionPage(from: answer))
        }
        return page
    }

    public func collection(_ item: MusicCollection) async throws -> MusicCollectionPage {
        guard item.kind == .station else {
            return try await collection(browseID: item.browseID, params: item.params)
        }
        let songs = try await watchQueue(playlistID: item.browseID, params: item.params)
        let items = songs.map { MusicShelfItem.song($0) }
        let shelves: [MusicShelf] = songs.isEmpty ? [] : [MusicShelf(title: "", items: items)]
        return MusicCollectionPage(
            title: item.title,
            subtitle: item.subtitle,
            thumbnailURL: item.thumbnailURL,
            shelves: shelves
        )
    }

    private func capture<T: Sendable>(
        _ operation: @Sendable () async throws -> T
    ) async -> Result<T, MusicError> {
        do {
            return .success(try await operation())
        } catch let error as MusicError {
            return .failure(error)
        } catch is CancellationError {
            return .failure(.cancelled)
        } catch {
            return .failure(.transport)
        }
    }

    // MARK: - Transport

    private func post(_ endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        // YouTube délivre un visitor ID dans `responseContext` : on le memorise
        // pour les appels suivants et on rejoue une fois la première requête qui
        // ne l'avait pas, comme le résolveur YouTubeKit.
        var sentVisitor = visitorData
        for attempt in 0..<2 {
            try Task.checkCancellation()
            let answer = try await postOnce(endpoint, body: body, visitorData: sentVisitor)
            guard let next = (answer["responseContext"] as? [String: Any])?["visitorData"] as? String,
                  !next.isEmpty else {
                return answer
            }
            let isNew = sentVisitor != next
            rememberVisitorData(next)
            if attempt == 0 && isNew {
                sentVisitor = next
                continue
            }
            return answer
        }
        throw MusicError.invalidResponse
    }

    private func postOnce(_ endpoint: String, body: [String: Any], visitorData: String?) async throws -> [String: Any] {
        let locale = localeProvider()
        let clientVersion: String
        if let configurationStore {
            clientVersion = await configurationStore.clientVersion()
        } else {
            clientVersion = self.clientVersion
        }
        try Task.checkCancellation()
        var client: [String: Any] = [
            "clientName": Self.clientName,
            "clientVersion": clientVersion,
            "hl": locale.hl,
            "gl": locale.gl,
        ]
        if let visitorData { client["visitorData"] = visitorData }

        var payload = body
        payload["context"] = ["client": client]

        guard let bodyData = try? JSONSerialization.data(withJSONObject: payload) else {
            throw MusicError.invalidResponse
        }
        guard let url = URL(string: "\(Self.base)/\(endpoint)?prettyPrint=false") else {
            throw MusicError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = bodyData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Self.origin, forHTTPHeaderField: "Origin")
        request.setValue(Self.origin + "/", forHTTPHeaderField: "Referer")
        request.setValue(Self.clientID, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch is CancellationError {
            throw MusicError.cancelled
        } catch let error as MusicError where error == .cancelled {
            throw error
        } catch {
            throw MusicError.transport
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw MusicError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw MusicError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= maximumResponseBytes else {
            throw MusicError.invalidResponse
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let answer = object as? [String: Any] else {
            throw MusicError.invalidResponse
        }
        return answer
    }

    // MARK: - Version client vivante

    /// Relit `INNERTUBE_CLIENT_VERSION` sur la coquille HTML de music.youtube.com,
    /// comme le client web lui-même. Renvoie le repli si la lecture échoue.
    public static func fetchLiveClientVersion(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        maximumResponseBytes: Int = 4 * 1024 * 1024
    ) async -> String {
        guard let url = URL(string: origin + "/") else { return fallbackClientVersion }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await http.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode),
                  data.count <= max(1, maximumResponseBytes),
                  let html = String(data: data, encoding: .utf8) else {
                return fallbackClientVersion
            }
            // "INNERTUBE_CLIENT_VERSION":"1.20250721.01.00"
            let pattern = #""INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)""#
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
               let range = Range(match.range(at: 1), in: html) {
                let version = String(html[range])
                if !version.isEmpty { return version }
            }
        } catch {
            // Repli silencieux : la version figée répond encore.
        }
        return fallbackClientVersion
    }
}

private extension Result where Failure == MusicError {
    var successValue: Success? {
        try? get()
    }

    var failureError: MusicError? {
        guard case .failure(let error) = self else { return nil }
        return error
    }
}
