import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol YouTubeResolving: Sendable {
    func resolve(videoID: YouTubeVideoID) async throws -> YouTubeStream
}

/// Resolves one video through a bounded ordered list of player clients.
/// No OAuth token, account data or SmartTube code is used by this type.
public struct YouTubeResolver: YouTubeResolving, Sendable {
    private let http: any YouTubeHTTPPerforming
    private let clients: [YouTubeClientProfile]
    private static let maximumProgressiveHeight = 720

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clients: [YouTubeClientProfile] = YouTubeClientProfile.defaultClients
    ) {
        self.http = http
        self.clients = clients
    }

    public func resolve(videoID: YouTubeVideoID) async throws -> YouTubeStream {
        var lastError: YouTubeError = .noPlayableStream

        for client in clients {
            try Task.checkCancellation()
            do {
                return try await resolve(using: client, videoID: videoID)
            } catch is CancellationError {
                throw YouTubeError.cancelled
            } catch let error as YouTubeError {
                if error == .cancelled { throw error }
                lastError = error
            } catch {
                lastError = .transport
            }
        }

        throw lastError
    }

    private func resolve(using client: YouTubeClientProfile, videoID: YouTubeVideoID) async throws -> YouTubeStream {
        var visitorData: String?

        // YouTube can issue a visitor ID on the first refused request. Retry
        // once with it, as the previous EnglobeD trailer resolver did.
        for _ in 0..<2 {
            try Task.checkCancellation()
            let answer = try await player(client: client, videoID: videoID, visitorData: visitorData)
            let status = (answer["playabilityStatus"] as? [String: Any])?["status"] as? String

            if status == "OK" {
                return try stream(from: answer, client: client)
            }

            if let nextVisitor = (answer["responseContext"] as? [String: Any])?["visitorData"] as? String,
               !nextVisitor.isEmpty {
                visitorData = nextVisitor
                continue
            }

            throw YouTubeError.playability(status ?? "UNKNOWN")
        }

        throw YouTubeError.noPlayableStream
    }

    private func stream(from answer: [String: Any], client: YouTubeClientProfile) throws -> YouTubeStream {
        guard let streaming = answer["streamingData"] as? [String: Any] else {
            throw YouTubeError.noPlayableStream
        }

        let url: URL
        let kind: YouTubeStreamKind
        if client.prefersHLS {
            guard let rawURL = streaming["hlsManifestUrl"] as? String,
                  let hlsURL = URL(string: rawURL) else {
                throw YouTubeError.noPlayableStream
            }
            url = hlsURL
            kind = .hls
        } else {
            guard let progressiveURL = Self.progressiveURL(from: streaming) else {
                throw YouTubeError.noPlayableStream
            }
            url = progressiveURL
            kind = .progressive
        }

        return YouTubeStream(
            url: url,
            originalLanguage: originalLanguage(from: streaming),
            kind: kind,
            httpHeaders: [
                "User-Agent": client.userAgent,
                "Origin": "https://www.youtube.com",
                "Referer": "https://www.youtube.com/",
            ],
            clientName: client.name,
            captionTracks: YouTubeCaptionParser.tracks(from: answer),
            audioTracks: YouTubeAudioParser.tracks(from: streaming)
        )
    }

    private static func progressiveURL(from streaming: [String: Any]) -> URL? {
        let formats = (streaming["formats"] as? [[String: Any]]) ?? []
        let candidates = formats.enumerated().compactMap { index, format -> ProgressiveFormat? in
            guard let rawURL = format["url"] as? String,
                  let url = URL(string: rawURL) else {
                return nil
            }
            let bitrate = (format["bitrate"] as? Int)
                ?? (format["averageBitrate"] as? Int)
                ?? 0
            return ProgressiveFormat(
                url: url,
                height: format["height"] as? Int,
                bitrate: bitrate,
                index: index
            )
        }
        let capped = candidates.filter { candidate in
            guard let height = candidate.height else { return false }
            return height > 0 && height <= maximumProgressiveHeight
        }
        guard !capped.isEmpty else { return candidates.first?.url }
        return capped.sorted { lhs, rhs in
            if lhs.height != rhs.height {
                return (lhs.height ?? 0) > (rhs.height ?? 0)
            }
            if lhs.bitrate != rhs.bitrate {
                return lhs.bitrate > rhs.bitrate
            }
            return lhs.index < rhs.index
        }.first?.url
    }

    private func originalLanguage(from streaming: [String: Any]) -> String? {
        let formats = streaming["adaptiveFormats"] as? [[String: Any]] ?? []
        let track = formats.lazy
            .compactMap { $0["audioTrack"] as? [String: Any] }
            .first { $0["audioIsDefault"] as? Bool == true }
        return (track?["id"] as? String)?
            .split(separator: ".")
            .first
            .map(String.init)
    }

    private func player(
        client: YouTubeClientProfile,
        videoID: YouTubeVideoID,
        visitorData: String?
    ) async throws -> [String: Any] {
        var context: [String: Any] = [
            "clientName": client.name,
            "clientVersion": client.version,
            "hl": "en",
            "gl": "US",
        ]
        for (key, value) in client.context {
            context[key] = value
        }
        if let visitorData {
            context["visitorData"] = visitorData
        }

        let body: [String: Any] = [
            "videoId": videoID.rawValue,
            "context": ["client": context],
            "contentCheckOk": true,
            "racyCheckOk": true,
        ]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
            throw YouTubeError.invalidResponse
        }

        var components = URLComponents(string: "https://www.youtube.com/youtubei/v1/player")!
        components.queryItems = [
            URLQueryItem(name: "prettyPrint", value: "false"),
        ]
        if let apiKey = client.apiKey {
            components.queryItems?.append(URLQueryItem(name: "key", value: apiKey))
        }
        guard let url = components.url else { throw YouTubeError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = bodyData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://www.youtube.com/", forHTTPHeaderField: "Referer")
        request.setValue(client.id, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }

        let (data, response) = try await http.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw YouTubeError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw YouTubeError.httpStatus(httpResponse.statusCode)
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let answer = object as? [String: Any] else {
            throw YouTubeError.invalidResponse
        }
        return answer
    }
}

private struct ProgressiveFormat {
    let url: URL
    let height: Int?
    let bitrate: Int
    let index: Int
}
