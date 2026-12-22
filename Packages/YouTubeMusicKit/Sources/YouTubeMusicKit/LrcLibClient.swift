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

    public init(http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP()) {
        self.http = http
    }

    /// Paroles du titre ; `nil` si LrcLib n'en a pas (404) ou si la réponse est vide.
    public func lyrics(
        track: String,
        artist: String,
        album: String? = nil,
        durationSeconds: Int? = nil
    ) async throws -> MusicLyrics? {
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
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let answer = object as? [String: Any] else {
            throw MusicError.invalidResponse
        }

        if let synced = answer["syncedLyrics"] as? String, !synced.isEmpty {
            let lines = Self.parseLRC(synced)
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
            // Le texte est ce qui suit le dernier timestamp de la ligne.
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
                    // .5 = 500 ms, .05 = 50 ms, .005 = 5 ms : on normalise sur 3 chiffres.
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
