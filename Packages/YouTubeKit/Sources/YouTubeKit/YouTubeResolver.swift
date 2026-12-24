import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol YouTubeResolving: Sendable {
    func resolve(videoID: YouTubeVideoID, maximumHeight: Int?) async throws -> YouTubeStream
    func details(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails
}

public extension YouTubeResolving {
    func resolve(videoID: YouTubeVideoID) async throws -> YouTubeStream {
        try await resolve(videoID: videoID, maximumHeight: nil)
    }
}

public struct YouTubeResolver: YouTubeResolving, Sendable {
    public static let playerEndpoint = "https://www.youtube.com/youtubei/v1/player"

    private let http: any YouTubeHTTPPerforming
    private let clients: [YouTubeClientProfile]
    let reporter: (any YouTubePlaybackReporting)?
    let resolutionID: UUID
    private let manifestDirectory: URL
    private let localeProvider: YouTubeInnerTubeLocaleProvider

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clients: [YouTubeClientProfile] = YouTubeClientProfile.defaultClients,
        reporter: (any YouTubePlaybackReporting)? = nil,
        resolutionID: UUID = UUID(),
        manifestDirectory: URL? = nil,
        localeProvider: @escaping YouTubeInnerTubeLocaleProvider = { .localFallback }
    ) {
        self.http = http
        self.clients = clients
        self.reporter = reporter
        self.resolutionID = resolutionID
        self.localeProvider = localeProvider
        if let manifestDirectory {
            self.manifestDirectory = manifestDirectory
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.manifestDirectory = caches.appendingPathComponent("englobed-youtube-hls", isDirectory: true)
        }
    }

    public func resolve(videoID: YouTubeVideoID, maximumHeight: Int?) async throws -> YouTubeStream {
        let resolutionStartedAt = Date()
        var lastError: YouTubeError = .noPlayableStream
        reporter?.record(event: YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: "resolution.start",
            videoID: videoID.rawValue,
            message: "clients=\(clients.count)"
        ))
        for (index, client) in clients.enumerated() {
            let startedAt = Date()
            var answer: YouTubePlayerAnswer?
            do {
                try Task.checkCancellation()
                let received = try await playerAnswer(using: client, videoID: videoID)
                answer = received
                let stream = try await stream(
                    from: try playableJSON(from: received),
                    client: client,
                    maximumHeight: maximumHeight,
                    videoID: videoID
                )
                reporter?.record(YouTubePlaybackAttempt(
                    resolutionID: resolutionID,
                    clientName: client.name,
                    endpoint: Self.playerEndpoint,
                    succeeded: true,
                    poTokenRequired: false,
                    requestedMaximumHeight: maximumHeight,
                    selectedHeight: stream.selectedQuality?.height,
                    kind: stream.kind
                ))
                reporter?.record(event: playerEvent(
                    stage: "player.success",
                    client: client,
                    videoID: videoID,
                    answer: received,
                    startedAt: startedAt,
                    selectedHeight: stream.selectedQuality?.height,
                    kind: stream.kind,
                    message: "resolved"
                ))
                return stream
            } catch is CancellationError {
                throw YouTubeError.cancelled
            } catch let error as YouTubeError {
                if error == .cancelled { throw error }
                lastError = error
                recordFailure(
                    error,
                    client: client,
                    videoID: videoID,
                    maximumHeight: maximumHeight,
                    answer: answer,
                    startedAt: startedAt
                )
            } catch {
                lastError = .transport
                recordFailure(
                    .transport,
                    client: client,
                    videoID: videoID,
                    maximumHeight: maximumHeight,
                    answer: answer,
                    startedAt: startedAt
                )
            }
            if index < clients.count - 1 {
                reporter?.record(event: YouTubeDiagnosticEvent(
                    resolutionID: resolutionID,
                    stage: "client.fallback",
                    videoID: videoID.rawValue,
                    clientName: client.name,
                    clientVersion: client.version,
                    duration: Date().timeIntervalSince(startedAt),
                    message: "nextClient"
                ))
            }
        }
        reporter?.record(event: YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: "resolution.failure",
            videoID: videoID.rawValue,
            duration: Date().timeIntervalSince(resolutionStartedAt),
            message: diagnosticMessage(lastError)
        ))
        throw lastError
    }

    public func details(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails {
        var lastError: YouTubeError = .invalidResponse
        for client in clients {
            do {
                try Task.checkCancellation()
                let answer = try await playerAnswer(using: client, videoID: videoID)
                guard let details = YouTubeVideoDetailsParser.details(from: try playableJSON(from: answer)) else {
                    throw YouTubeError.invalidResponse
                }
                return details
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

    private func playerAnswer(
        using client: YouTubeClientProfile,
        videoID: YouTubeVideoID
    ) async throws -> YouTubePlayerAnswer {
        var visitorData: String?
        var lastAnswer: YouTubePlayerAnswer?
        for _ in 0..<2 {
            try Task.checkCancellation()
            let response = try await player(client: client, videoID: videoID, visitorData: visitorData)
            let answer = response.answer
            lastAnswer = answer
            if answer.playabilityStatus == "OK" {
                return answer
            }
            let responseVisitor = (answer.json["responseContext"] as? [String: Any])?["visitorData"] as? String
            if let responseVisitor, !responseVisitor.isEmpty {
                visitorData = responseVisitor
                continue
            }
            break
        }
        guard let lastAnswer else { throw YouTubeError.invalidResponse }
        return lastAnswer
    }

    private func playableJSON(from answer: YouTubePlayerAnswer) throws -> [String: Any] {
        guard answer.playabilityStatus == "OK" else {
            let status = answer.playabilityStatus ?? "UNKNOWN"
            let reason = answer.playabilityReason.map { "\(status): \($0)" } ?? status
            throw YouTubeError.playability(reason)
        }
        return answer.json
    }

    private func stream(
        from answer: [String: Any],
        client: YouTubeClientProfile,
        maximumHeight: Int?,
        videoID: YouTubeVideoID
    ) async throws -> YouTubeStream {
        guard let streaming = answer["streamingData"] as? [String: Any] else {
            throw YouTubeError.noPlayableStream
        }
        let progressiveFormats = YouTubeProgressiveParser.formats(from: streaming)
        let progressiveOptions = progressiveFormats.enumerated().map { offset, format in
            YouTubeQualityOption(
                id: "progressive-\(offset)-\(format.itag ?? 0)",
                url: format.url,
                kind: .progressive,
                itag: format.itag,
                height: format.height,
                bitrate: format.bitrate,
                qualityLabel: format.qualityLabel
            )
        }
        let isLive = YouTubeVideoDetailsParser.isLive(from: answer)
        let audioTracks = YouTubeAudioParser.tracks(from: streaming)
        let originalLanguage = audioTracks.first { $0.isDefault }?.languageCode
            ?? audioTracks.first?.languageCode
        let headers = [
            "User-Agent": client.userAgent,
            "Origin": "https://www.youtube.com",
            "Referer": "https://www.youtube.com/",
        ]
        let captions = YouTubeCaptionParser.tracks(from: answer)
        let videoDetails = YouTubeVideoDetailsParser.details(from: answer)

        func makeStream(
            url: URL,
            kind: YouTubeStreamKind,
            options: [YouTubeQualityOption],
            selectedID: String?,
            isLocalManifest: Bool = false
        ) -> YouTubeStream {
            YouTubeStream(
                url: url,
                originalLanguage: originalLanguage,
                channelID: videoDetails?.channelID,
                channelName: videoDetails?.channelName,
                kind: kind,
                isLive: isLive,
                httpHeaders: headers,
                clientName: client.name,
                captionTracks: captions,
                audioTracks: audioTracks,
                progressiveFormats: progressiveFormats,
                qualityOptions: options,
                selectedQualityID: selectedID,
                requestedMaximumHeight: maximumHeight,
                isLocalManifest: isLocalManifest,
                resolutionID: resolutionID
            )
        }

        var hlsError: YouTubeError?
        if client.prefersHLS,
           let rawURL = streaming["hlsManifestUrl"] as? String,
           let hlsURL = URL(string: rawURL) {
            if maximumHeight == nil {
                var options: [YouTubeQualityOption] = []
                let startedAt = Date()
                do {
                    let manifest = try await fetchManifest(url: hlsURL, client: client)
                    options = YouTubeHLSManifest.qualityOptions(from: manifest, baseURL: hlsURL)
                    recordManifestEvent(
                        stage: "hls.success",
                        client: client,
                        videoID: videoID,
                        startedAt: startedAt,
                        message: "manifestParsed"
                    )
                } catch {
                    recordManifestEvent(
                        stage: "hls.failure",
                        client: client,
                        videoID: videoID,
                        startedAt: startedAt,
                        message: diagnosticMessage(error)
                    )
                }
                reporter?.record(event: YouTubeDiagnosticEvent(
                    resolutionID: resolutionID,
                    stage: "format.selected",
                    videoID: videoID.rawValue,
                    clientName: client.name,
                    clientVersion: client.version,
                    formatCount: options.count,
                    streamKind: .hls,
                    message: "adaptive"
                ))
                return makeStream(url: hlsURL, kind: .hls, options: options, selectedID: nil)
            }
            let startedAt = Date()
            do {
                let manifest = try await fetchManifest(url: hlsURL, client: client)
                recordManifestEvent(
                    stage: "hls.success",
                    client: client,
                    videoID: videoID,
                    startedAt: startedAt,
                    message: "manifestParsed"
                )
                let options = YouTubeHLSManifest.qualityOptions(from: manifest, baseURL: hlsURL)
                guard let selected = YouTubePlaybackPolicy.qualityOption(
                    in: options,
                    maximumHeight: maximumHeight ?? 0
                ) else {
                    throw YouTubeError.noPlayableStream
                }
                let localURL = try YouTubeHLSManifest.writeFilteredManifest(
                    from: manifest,
                    baseURL: hlsURL,
                    selectedID: selected.id,
                    directory: manifestDirectory
                )
                reporter?.record(event: YouTubeDiagnosticEvent(
                    resolutionID: resolutionID,
                    stage: "format.selected",
                    videoID: videoID.rawValue,
                    clientName: client.name,
                    clientVersion: client.version,
                    formatCount: options.count,
                    selectedHeight: selected.height,
                    streamKind: .hls,
                    message: "localManifest"
                ))
                return makeStream(
                    url: localURL,
                    kind: .hls,
                    options: options,
                    selectedID: selected.id,
                    isLocalManifest: true
                )
            } catch let error as YouTubeError {
                hlsError = error
                recordManifestEvent(
                    stage: "hls.failure",
                    client: client,
                    videoID: videoID,
                    startedAt: startedAt,
                    message: diagnosticMessage(error)
                )
            } catch {
                hlsError = .transport
                recordManifestEvent(
                    stage: "hls.failure",
                    client: client,
                    videoID: videoID,
                    startedAt: startedAt,
                    message: "transport"
                )
            }
        }

        let selectedFormat: YouTubeProgressiveFormat?
        if let maximumHeight {
            selectedFormat = YouTubePlaybackPolicy.progressiveFormat(
                in: progressiveFormats,
                maximumHeight: maximumHeight
            )
        } else {
            selectedFormat = YouTubePlaybackPolicy.automaticProgressiveFormat(in: progressiveFormats)
        }
        if let selectedFormat, !isLive {
            let selected = progressiveOptions.first {
                $0.url == selectedFormat.url && $0.itag == selectedFormat.itag
            }
            reporter?.record(event: YouTubeDiagnosticEvent(
                resolutionID: resolutionID,
                stage: "format.selected",
                videoID: videoID.rawValue,
                clientName: client.name,
                clientVersion: client.version,
                formatCount: progressiveFormats.count,
                selectedHeight: selectedFormat.height,
                streamKind: .progressive,
                message: "progressive"
            ))
            return makeStream(
                url: selectedFormat.url,
                kind: .progressive,
                options: progressiveOptions,
                selectedID: selected?.id
            )
        }
        if let hlsError {
            reporter?.record(event: YouTubeDiagnosticEvent(
                resolutionID: resolutionID,
                stage: "format.failure",
                videoID: videoID.rawValue,
                clientName: client.name,
                clientVersion: client.version,
                formatCount: progressiveFormats.count,
                message: diagnosticMessage(hlsError)
            ))
            throw hlsError
        }
        reporter?.record(event: YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: "format.failure",
            videoID: videoID.rawValue,
            clientName: client.name,
            clientVersion: client.version,
            formatCount: progressiveFormats.count,
            message: "noPlayableStream"
        ))
        throw YouTubeError.noPlayableStream
    }

    private func fetchManifest(
        url: URL,
        client: YouTubeClientProfile
    ) async throws -> String {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://www.youtube.com/", forHTTPHeaderField: "Referer")
        let (data, response) = try await http.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw YouTubeError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw YouTubeError.httpStatus(httpResponse.statusCode)
        }
        guard data.count <= 2 * 1024 * 1024,
              let manifest = String(data: data, encoding: .utf8),
              manifest.contains("#EXTM3U") else {
            throw YouTubeError.invalidResponse
        }
        return manifest
    }

    private func player(
        client: YouTubeClientProfile,
        videoID: YouTubeVideoID,
        visitorData: String?
    ) async throws -> YouTubePlayerHTTPResponse {
        let startedAt = Date()
        var responseStatus: Int?
        do {
            var context: [String: Any] = [
                "clientName": client.name,
                "clientVersion": client.version,
            ]
            for (key, value) in client.context {
                context[key] = value
            }
            let locale = localeProvider()
            context["hl"] = locale.hl
            context["gl"] = locale.gl
            if let visitorData {
                context["visitorData"] = visitorData
            }
            let body: [String: Any] = [
                "videoId": videoID.rawValue,
                "context": ["client": context],
                "contentCheckOk": true,
                "racyCheckOk": true,
            ]
            guard let bodyData = try? JSONSerialization.data(withJSONObject: body),
                  var components = URLComponents(string: Self.playerEndpoint) else {
                throw YouTubeError.invalidResponse
            }
            components.queryItems = [URLQueryItem(name: "prettyPrint", value: "false")]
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
            responseStatus = httpResponse.statusCode
            guard (200..<300).contains(httpResponse.statusCode) else {
                throw YouTubeError.httpStatus(httpResponse.statusCode)
            }
            guard let object = try? JSONSerialization.jsonObject(with: data),
                  let json = object as? [String: Any] else {
                throw YouTubeError.invalidResponse
            }
            let answer = makePlayerAnswer(
                json: json,
                httpStatus: httpResponse.statusCode,
                requestVisitorData: visitorData
            )
            reporter?.record(event: playerEvent(
                stage: "player.response",
                client: client,
                videoID: videoID,
                answer: answer,
                startedAt: startedAt,
                message: "response",
                requestVisitorData: visitorData,
                httpStatusOverride: responseStatus
            ))
            return YouTubePlayerHTTPResponse(answer: answer)
        } catch is CancellationError {
            throw YouTubeError.cancelled
        } catch let error as YouTubeError {
            reporter?.record(event: playerEvent(
                stage: "player.response",
                client: client,
                videoID: videoID,
                answer: nil,
                startedAt: startedAt,
                message: diagnosticMessage(error),
                error: error,
                requestVisitorData: visitorData,
                httpStatusOverride: responseStatus
            ))
            throw error
        } catch {
            reporter?.record(event: playerEvent(
                stage: "player.response",
                client: client,
                videoID: videoID,
                answer: nil,
                startedAt: startedAt,
                message: "transport",
                error: YouTubeError.transport,
                requestVisitorData: visitorData,
                httpStatusOverride: responseStatus
            ))
            throw error
        }
    }

}
