import Foundation

public struct YouTubeConfigurationSnapshot: Equatable, Sendable {
    public let configuration: YouTubePlaybackConfiguration
    public let source: YouTubeConfigurationSource
    public let lastFetchedAt: Date?
    public let lastError: YouTubeConfigurationError?

    public init(
        configuration: YouTubePlaybackConfiguration,
        source: YouTubeConfigurationSource,
        lastFetchedAt: Date?,
        lastError: YouTubeConfigurationError?
    ) {
        self.configuration = configuration
        self.source = source
        self.lastFetchedAt = lastFetchedAt
        self.lastError = lastError
    }
}
