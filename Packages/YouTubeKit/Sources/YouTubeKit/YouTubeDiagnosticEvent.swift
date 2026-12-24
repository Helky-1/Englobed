import Foundation

public struct YouTubeDiagnosticEvent: Equatable, Sendable {
    public let date: Date
    public let resolutionID: UUID?
    public let stage: String
    public let videoID: String?
    public let clientName: String?
    public let clientVersion: String?
    public let duration: TimeInterval?
    public let httpStatus: Int?
    public let playabilityStatus: String?
    public let playabilityReason: String?
    public let visitorDataPresent: Bool?
    public let streamingDataPresent: Bool?
    public let hlsManifestURLPresent: Bool?
    public let formatCount: Int?
    public let selectedHeight: Int?
    public let streamKind: YouTubeStreamKind?
    public let message: String?

    public init(
        date: Date = .now,
        resolutionID: UUID? = nil,
        stage: String,
        videoID: String? = nil,
        clientName: String? = nil,
        clientVersion: String? = nil,
        duration: TimeInterval? = nil,
        httpStatus: Int? = nil,
        playabilityStatus: String? = nil,
        playabilityReason: String? = nil,
        visitorDataPresent: Bool? = nil,
        streamingDataPresent: Bool? = nil,
        hlsManifestURLPresent: Bool? = nil,
        formatCount: Int? = nil,
        selectedHeight: Int? = nil,
        streamKind: YouTubeStreamKind? = nil,
        message: String? = nil
    ) {
        self.date = date
        self.resolutionID = resolutionID
        self.stage = stage
        self.videoID = videoID
        self.clientName = clientName
        self.clientVersion = clientVersion
        self.duration = duration
        self.httpStatus = httpStatus
        self.playabilityStatus = playabilityStatus
        self.playabilityReason = playabilityReason
        self.visitorDataPresent = visitorDataPresent
        self.streamingDataPresent = streamingDataPresent
        self.hlsManifestURLPresent = hlsManifestURLPresent
        self.formatCount = formatCount
        self.selectedHeight = selectedHeight
        self.streamKind = streamKind
        self.message = message
    }
}
