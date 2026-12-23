import Foundation

public enum YouTubeStreamKind: String, Sendable, Equatable {
    case hls
    case progressive
}

public struct YouTubeStream: Equatable, Sendable {
    public let url: URL
    public let originalLanguage: String?
    public let channelID: String?
    public let channelName: String?
    public let kind: YouTubeStreamKind
    public let isLive: Bool
    public let httpHeaders: [String: String]
    public let clientName: String
    public let captionTracks: [YouTubeCaptionTrack]
    public let audioTracks: [YouTubeAudioTrack]
    public let progressiveFormats: [YouTubeProgressiveFormat]
    public let qualityOptions: [YouTubeQualityOption]
    public let selectedQualityID: String?
    public let requestedMaximumHeight: Int?
    public let isLocalManifest: Bool
    public let resolutionID: UUID

    public init(
        url: URL,
        originalLanguage: String? = nil,
        channelID: String? = nil,
        channelName: String? = nil,
        kind: YouTubeStreamKind,
        isLive: Bool = false,
        httpHeaders: [String: String] = [:],
        clientName: String = "",
        captionTracks: [YouTubeCaptionTrack] = [],
        audioTracks: [YouTubeAudioTrack] = [],
        progressiveFormats: [YouTubeProgressiveFormat] = [],
        qualityOptions: [YouTubeQualityOption] = [],
        selectedQualityID: String? = nil,
        requestedMaximumHeight: Int? = nil,
        isLocalManifest: Bool = false,
        resolutionID: UUID = UUID()
    ) {
        self.url = url
        self.originalLanguage = originalLanguage
        self.channelID = channelID
        self.channelName = channelName
        self.kind = kind
        self.isLive = isLive
        self.httpHeaders = httpHeaders
        self.clientName = clientName
        self.captionTracks = captionTracks
        self.audioTracks = audioTracks
        self.progressiveFormats = progressiveFormats
        self.qualityOptions = qualityOptions
        self.selectedQualityID = selectedQualityID
        self.requestedMaximumHeight = requestedMaximumHeight
        self.isLocalManifest = isLocalManifest
        self.resolutionID = resolutionID
    }

    public var selectedQuality: YouTubeQualityOption? {
        qualityOptions.first { $0.id == selectedQualityID }
    }

    public var hasPlayableURL: Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "http" || scheme == "https" { return true }
        return scheme == "file" && isLocalManifest
    }
}

public enum YouTubeError: Error, LocalizedError, Equatable, Sendable {
    case invalidVideoID
    case invalidResponse
    case httpStatus(Int)
    case playability(String)
    case noPlayableStream
    case transport
    case engine(String)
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
        case .engine(let message):
            return "AetherEngine failed: \(message)"
        case .cancelled:
            return "The YouTube request was cancelled."
        }
    }
}
