import Foundation

public enum YouTubeStreamKind: String, Sendable {
    case hls
    case progressive
}

/// A resolved, short-lived YouTube playback URL and the headers its client expects.
public struct YouTubeStream: Equatable, Sendable {
    public let url: URL
    public let originalLanguage: String?
    public let kind: YouTubeStreamKind
    public let isLive: Bool
    public let httpHeaders: [String: String]
    public let clientName: String
    public let captionTracks: [YouTubeCaptionTrack]
    public let audioTracks: [YouTubeAudioTrack]
    public let progressiveFormats: [YouTubeProgressiveFormat]

    public init(
        url: URL,
        originalLanguage: String? = nil,
        kind: YouTubeStreamKind,
        isLive: Bool = false,
        httpHeaders: [String: String] = [:],
        clientName: String = "",
        captionTracks: [YouTubeCaptionTrack] = [],
        audioTracks: [YouTubeAudioTrack] = [],
        progressiveFormats: [YouTubeProgressiveFormat] = []
    ) {
        self.url = url
        self.originalLanguage = originalLanguage
        self.kind = kind
        self.isLive = isLive
        self.httpHeaders = httpHeaders
        self.clientName = clientName
        self.captionTracks = captionTracks
        self.audioTracks = audioTracks
        self.progressiveFormats = progressiveFormats
    }
}

public enum YouTubeError: Error, LocalizedError, Equatable, Sendable {
    case invalidVideoID
    case invalidResponse
    case httpStatus(Int)
    case playability(String)
    case noPlayableStream
    case transport
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidVideoID:
            return "The YouTube video ID is invalid."
        case .invalidResponse:
            return "YouTube returned an invalid response."
        case .httpStatus(let status):
            return "YouTube returned HTTP \(status)."
        case .playability(let status):
            return "This YouTube video is not playable (\(status))."
        case .noPlayableStream:
            return "No playable YouTube stream was found."
        case .transport:
            return "The YouTube request failed."
        case .cancelled:
            return "The YouTube request was cancelled."
        }
    }
}
