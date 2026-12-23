import Foundation

public struct YouTubePlaybackAttempt: Equatable, Sendable {
    public let resolutionID: UUID
    public let date: Date
    public let clientName: String
    public let endpoint: String
    public let succeeded: Bool
    public let error: YouTubeError?
    public let poTokenRequired: Bool?
    public let requestedMaximumHeight: Int?
    public let selectedHeight: Int?
    public let kind: YouTubeStreamKind?

    public init(
        resolutionID: UUID,
        date: Date = .now,
        clientName: String,
        endpoint: String,
        succeeded: Bool,
        error: YouTubeError? = nil,
        poTokenRequired: Bool? = nil,
        requestedMaximumHeight: Int?,
        selectedHeight: Int? = nil,
        kind: YouTubeStreamKind? = nil
    ) {
        self.resolutionID = resolutionID
        self.date = date
        self.clientName = clientName
        self.endpoint = endpoint
        self.succeeded = succeeded
        self.error = error
        self.poTokenRequired = poTokenRequired
        self.requestedMaximumHeight = requestedMaximumHeight
        self.selectedHeight = selectedHeight
        self.kind = kind
    }

    public var httpStatus: Int? {
        guard case .httpStatus(let status)? = error else { return nil }
        return status
    }
}
