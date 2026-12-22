import Foundation

public struct YouTubeInnerTubeAuthorization: Equatable, Sendable {
    public let accessToken: String
    public let clientName: String
    public let clientID: String
    public let clientVersion: String
    public let baseURL: URL
    public let origin: String
    public let userAgent: String?

    public init(
        accessToken: String,
        clientName: String,
        clientID: String,
        clientVersion: String,
        baseURL: URL,
        origin: String = "https://www.youtube.com",
        userAgent: String? = nil
    ) {
        self.accessToken = accessToken
        self.clientName = clientName
        self.clientID = clientID
        self.clientVersion = clientVersion
        self.baseURL = baseURL
        self.origin = origin
        self.userAgent = userAgent
    }
}
