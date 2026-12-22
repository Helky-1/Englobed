import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol YouTubeResolving: Sendable {
    func resolve(videoID: YouTubeVideoID, itag: Int?) async throws -> YouTubeStream
    func details(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails
}

public extension YouTubeResolving {
    func resolve(videoID: YouTubeVideoID) async throws -> YouTubeStream {
        try await resolve(videoID: videoID, itag: nil)
    }
}

/// Resolves one video through a bounded ordered list of player clients.
/// No OAuth token, account data or SmartTube code is used by this type.
public struct YouTubeResolver: YouTubeResolving, Sendable {
    private let http: any YouTubeHTTPPerforming
    private let clients: [YouTubeClientProfile]

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clients: [YouTubeClientProfile] = YouTubeClientProfile.defaultClients
    ) {
        self.http = http
        self.clients = clients
    }

    public func resolve(videoID: YouTubeVideoID, itag: Int?) async throws -> YouTubeStream {
        var lastError: YouTubeError = .noPlayableStream

        for client in clients {
            try Task.checkCancellation()
            if itag != nil && client.prefersHLS { continue }
            do {
                return try await resolve(using: client, videoID: videoID, itag: itag)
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

    public func details(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails {
        var lastError: YouTubeError = .invalidResponse

        for client in clients {
            try Task.checkCancellation()
            do {
                return try await details(using: client, videoID: videoID)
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

    private func resolve(
        using client: YouTubeClientProfile,
        videoID: YouTubeVideoID,
        itag: Int?
    ) async throws -> YouTubeStream {
        let answer = try await playerAnswer(using: client, videoID: videoID)
        return try stream(from: answer, client: client, itag: itag)
    }

    private func details(
        using client: YouTubeClientProfile,
        videoID: YouTubeVideoID
    ) async throws -> YouTubeVideoDetails {
        let answer = try await playerAnswer(using: client, videoID: videoID)
        guard let details = YouTubeVideoDetailsParser.details(from: answer) else {
            throw YouTubeError.invalidResponse
        }
        return details
    }

    private func playerAnswer(
        using client: YouTubeClientProfile,
        videoID: YouTubeVideoID
    ) async throws -> [String: Any] {
        var visitorData: String?

        // YouTube can issue a visitor ID on the first refused request. Retry
        // once with it, as the previous EnglobeD trailer resolver did.
        for _ in 0..<2 {
            try Task.checkCancellation()
            let answer = try await player(client: client, videoID: videoID, visitorData: visitorData)
            let status = (answer["playabilityStatus"] as? [String: Any])?["status"] as? String

            if status == "OK" { return answer }

            if let nextVisitor = (answer["responseContext"] as? [String: Any])?["visitorData"] as? String,
               !nextVisitor.isEmpty {
                visitorData = nextVisitor
                continue
            }

            throw YouTubeError.playability(status ?? "UNKNOWN")
        }

        throw YouTubeError.noPlayableStream
    }

    private func stream(
        from answer: [String: Any],
        client: YouTubeClientProfile,
        itag: Int?
    ) throws -> YouTubeStream {
        guard let streaming = answer["streamingData"] as? [String: Any] else {
            throw YouTubeError.noPlayableStream
        }

        let progressiveFormats = YouTubeProgressiveParser.formats(from: streaming)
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
            let selectedFormat: YouTubeProgressiveFormat?
            if let itag {
                selectedFormat = progressiveFormats.first { $0.itag == itag }
            } else {
                selectedFormat = YouTubePlaybackPolicy.automaticProgressiveFormat(in: progressiveFormats)
            }
            guard let selectedFormat else { throw YouTubeError.noPlayableStream }
            url = selectedFormat.url
            kind = .progressive
        }

        let isLive = YouTubeVideoDetailsParser.isLive(from: answer)
        if isLive, kind != .hls { throw YouTubeError.noPlayableStream }

        let audioTracks = YouTubeAudioParser.tracks(from: streaming)
        let originalLanguage = audioTracks.first { $0.isDefault }?.languageCode
            ?? audioTracks.first?.languageCode

        return YouTubeStream(
            url: url,
            originalLanguage: originalLanguage,
            kind: kind,
            isLive: isLive,
            httpHeaders: [
                "User-Agent": client.userAgent,
                "Origin": "https://www.youtube.com",
                "Referer": "https://www.youtube.com/",
            ],
            clientName: client.name,
            captionTracks: YouTubeCaptionParser.tracks(from: answer),
            audioTracks: audioTracks,
            progressiveFormats: progressiveFormats
        )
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
