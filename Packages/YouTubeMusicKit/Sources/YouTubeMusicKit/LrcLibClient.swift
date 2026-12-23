import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import YouTubeKit

/// Client LrcLib (https://lrclib.net) — paroles synchronisées (LRC) ou simples.
/// API publique gratuite, sans clé. Un 404 signifie « pas de paroles » : ce n'est
/// pas une erreur, l'appelant reçoit `nil`.
public struct LrcLibClient: Sendable {
    public static let base = "https://lrclib.net/api"

    private let http: any YouTubeHTTPPerforming
    private let cache: LrcLibLyricCache?
    private let maximumResponseBytes: Int

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        cache: LrcLibLyricCache? = nil,
        maximumResponseBytes: Int = 1024 * 1024
    ) {
        self.http = http
        self.cache = cache
        self.maximumResponseBytes = max(1, maximumResponseBytes)
    }

    public func lyrics(
        track: String,
        artist: String,
        album: String? = nil,
        durationSeconds: Int? = nil
    ) async throws -> MusicLyrics? {
        let key = LrcLibCacheKey(
            track: track,
            artist: artist,
            album: album,
            durationSeconds: durationSeconds
        )
        if let cache {
            let cached = await cache.lyrics(for: key)
            if let cached { return cached }
        }

        var components = URLComponents(string: Self.base + "/get")!
        var items = [
            URLQueryItem(name: "track_name", value: track),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        if let album, !album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        if let durationSeconds, durationSeconds > 0 {
            items.append(URLQueryItem(name: "duration", value: String(durationSeconds)))
        }
        components.queryItems = items
        guard components.url != nil else { throw MusicError.invalidResponse }
        let object = try await get(components)
        guard let object else { return nil }
        guard let answer = object as? [String: Any] else { throw MusicError.invalidResponse }
        let lyrics = Self.parseLyrics(from: answer)
        if let lyrics, let cache {
            await cache.store(lyrics, for: key)
        }
        return lyrics
    }

    public func search(
        track: String,
        artist: String,
        limit: Int = 10
    ) async throws -> [LrcLibSearchResult] {
        var components = URLComponents(string: Self.base + "/search")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: track),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "limit", value: String(min(max(1, limit), 20))),
        ]
        guard components.url != nil else { throw MusicError.invalidResponse }
        let object = try await get(components)
        guard let object else { return [] }
        guard let answers = object as? [[String: Any]] else { throw MusicError.invalidResponse }
        return answers.compactMap(Self.searchResult)
    }

    private func get(_ components: URLComponents) async throws -> Any? {
        guard let url = components.url else { throw MusicError.invalidResponse }
        var request = URLRequest(url: url)
        request.setValue("EnglobeD (tvOS)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await http.data(for: request)
        } catch is CancellationError {
            throw MusicError.cancelled
        } catch {
            throw MusicError.transport
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw MusicError.invalidResponse
        }
        if httpResponse.statusCode == 404 {
            return nil
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw MusicError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= maximumResponseBytes else {
            throw MusicError.invalidResponse
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) else {
            throw MusicError.invalidResponse
        }
        return object
    }

    private static func parseLyrics(from answer: [String: Any]) -> MusicLyrics? {
        if let synced = answer["syncedLyrics"] as? String, !synced.isEmpty {
            let lines = parseLRC(synced)
            if !lines.isEmpty {
                return MusicLyrics(lines: lines, source: "lrclib")
            }
        }
        if let plain = answer["plainLyrics"] as? String, !plain.isEmpty {
            let lines = plain.split(separator: "\n").map {
                LyricLine(startSeconds: nil, text: $0.trimmingCharacters(in: .whitespaces))
            }.filter { !$0.text.isEmpty }
            if !lines.isEmpty {
                return MusicLyrics(lines: lines, source: "lrclib")
            }
        }
        return nil
    }

    private static func searchResult(from answer: [String: Any]) -> LrcLibSearchResult? {
        guard let id = answer["id"] as? Int,
              let trackName = answer["track_name"] as? String,
              !trackName.isEmpty,
              let lyrics = parseLyrics(from: answer) else { return nil }
        return LrcLibSearchResult(
            id: id,
            trackName: trackName,
            artistName: answer["artist_name"] as? String ?? "",
            albumName: answer["album_name"] as? String,
            durationSeconds: answer["duration"] as? Int,
            lyrics: lyrics
        )
    }

    /// Parse un texte LRC : `[mm:ss.xx] ligne`, plusieurs timestamps par ligne
    /// possibles ; les balises de métadonnée (`[ar:…]`, `[ti:…]`…) sont ignorées.
    public static func parseLRC(_ lrc: String) -> [LyricLine] {
        let timestamp = #"\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: timestamp) else { return [] }
        var lines: [LyricLine] = []
        for rawLine in lrc.split(separator: "\n") {
            let line = String(rawLine)
            let range = NSRange(line.startIndex..., in: line)
            let matches = regex.matches(in: line, range: range)
            guard !matches.isEmpty else { continue }
            guard let last = matches.last, let endRange = Range(last.range, in: line) else { continue }
            let text = line[endRange.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            for match in matches {
                guard let minRange = Range(match.range(at: 1), in: line),
                      let secRange = Range(match.range(at: 2), in: line) else { continue }
                let minutes = Int(line[minRange]) ?? 0
                let seconds = Int(line[secRange]) ?? 0
                var fraction = 0.0
                if match.range(at: 3).location != NSNotFound,
                   let fracRange = Range(match.range(at: 3), in: line) {
                    let fracText = line[fracRange]
                    let padded = String((fracText + "00").prefix(3))
                    fraction = Double(padded) ?? 0
                    fraction /= 1000
                }
                lines.append(LyricLine(
                    startSeconds: Double(minutes * 60 + seconds) + fraction,
                    text: text
                ))
            }
        }
        return lines.sorted { ($0.startSeconds ?? 0) < ($1.startSeconds ?? 0) }
    }
}
