import Foundation

public struct YouTubeInnerTubeConfiguration: Equatable, Sendable {
    public let clientVersion: String
    public let apiKey: String?

    public init(clientVersion: String, apiKey: String?) {
        self.clientVersion = clientVersion
        self.apiKey = apiKey
    }
}
