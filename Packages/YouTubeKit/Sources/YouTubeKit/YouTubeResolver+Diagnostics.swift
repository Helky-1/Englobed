import Foundation

struct YouTubePlayerHTTPResponse {
    let answer: YouTubePlayerAnswer
}

struct YouTubePlayerAnswer {
    let json: [String: Any]
    let httpStatus: Int
    let visitorDataPresent: Bool
    let playabilityStatus: String?
    let playabilityReason: String?
    let streamingDataPresent: Bool
    let hlsManifestURLPresent: Bool
    let formatCount: Int
}

extension YouTubeResolver {
    func makePlayerAnswer(
        json: [String: Any],
        httpStatus: Int,
        requestVisitorData: String?
    ) -> YouTubePlayerAnswer {
        let playability = json["playabilityStatus"] as? [String: Any]
        let responseVisitor = (json["responseContext"] as? [String: Any])?["visitorData"] as? String
        let streaming = json["streamingData"] as? [String: Any]
        let formats = streaming?["formats"] as? [Any]
        let adaptiveFormats = streaming?["adaptiveFormats"] as? [Any]
        let hlsManifest = streaming?["hlsManifestUrl"] as? String
        return YouTubePlayerAnswer(
            json: json,
            httpStatus: httpStatus,
            visitorDataPresent: requestVisitorData != nil || responseVisitor?.isEmpty == false,
            playabilityStatus: playability?["status"] as? String,
            playabilityReason: playability?["reason"] as? String,
            streamingDataPresent: streaming != nil,
            hlsManifestURLPresent: hlsManifest?.isEmpty == false,
            formatCount: (formats?.count ?? 0) + (adaptiveFormats?.count ?? 0)
        )
    }

    func playerEvent(
        stage: String,
        client: YouTubeClientProfile,
        videoID: YouTubeVideoID,
        answer: YouTubePlayerAnswer?,
        startedAt: Date,
        selectedHeight: Int? = nil,
        kind: YouTubeStreamKind? = nil,
        message: String?,
        error: YouTubeError? = nil,
        requestVisitorData: String? = nil,
        httpStatusOverride: Int? = nil
    ) -> YouTubeDiagnosticEvent {
        var status = answer?.playabilityStatus
        var reason = answer?.playabilityReason
        if status == nil, case .playability(let playability)? = error {
            let parts = playability.split(separator: ":", maxSplits: 1).map(String.init)
            status = parts.first
            if parts.count > 1 { reason = parts[1] }
        }
        var httpStatus = answer?.httpStatus ?? httpStatusOverride
        if httpStatus == nil, case .httpStatus(let code)? = error {
            httpStatus = code
        }
        return YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: stage,
            videoID: videoID.rawValue,
            clientName: client.name,
            clientVersion: client.version,
            duration: Date().timeIntervalSince(startedAt),
            httpStatus: httpStatus,
            playabilityStatus: status,
            playabilityReason: reason,
            visitorDataPresent: answer?.visitorDataPresent ?? (requestVisitorData != nil ? true : nil),
            streamingDataPresent: answer?.streamingDataPresent,
            hlsManifestURLPresent: answer?.hlsManifestURLPresent,
            formatCount: answer?.formatCount,
            selectedHeight: selectedHeight,
            streamKind: kind,
            message: message
        )
    }

    func recordFailure(
        _ error: YouTubeError,
        client: YouTubeClientProfile,
        videoID: YouTubeVideoID,
        maximumHeight: Int?,
        answer: YouTubePlayerAnswer?,
        startedAt: Date
    ) {
        var poTokenRequired: Bool?
        if case .playability(let message) = error {
            let normalized = message.lowercased()
            if normalized.contains("po token") || normalized.contains("potoken")
                || normalized.contains("po_token") {
                poTokenRequired = true
            }
        }
        reporter?.record(YouTubePlaybackAttempt(
            resolutionID: resolutionID,
            clientName: client.name,
            endpoint: Self.playerEndpoint,
            succeeded: false,
            error: error,
            poTokenRequired: poTokenRequired,
            requestedMaximumHeight: maximumHeight
        ))
        reporter?.record(event: playerEvent(
            stage: "player.failure",
            client: client,
            videoID: videoID,
            answer: answer,
            startedAt: startedAt,
            message: diagnosticMessage(error),
            error: error
        ))
    }

    func recordManifestEvent(
        stage: String,
        client: YouTubeClientProfile,
        videoID: YouTubeVideoID,
        startedAt: Date,
        message: String
    ) {
        reporter?.record(event: YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: stage,
            videoID: videoID.rawValue,
            clientName: client.name,
            clientVersion: client.version,
            duration: Date().timeIntervalSince(startedAt),
            message: message
        ))
    }

    func diagnosticMessage(_ error: Error) -> String {
        guard let error = error as? YouTubeError else { return "transport" }
        switch error {
        case .invalidVideoID: return "invalidVideoID"
        case .invalidResponse: return "invalidResponse"
        case .httpStatus(let status): return "httpStatus=\(status)"
        case .playability: return "playability"
        case .noPlayableStream: return "noPlayableStream"
        case .transport: return "transport"
        case .engine: return "engine"
        case .cancelled: return "cancelled"
        }
    }
}
