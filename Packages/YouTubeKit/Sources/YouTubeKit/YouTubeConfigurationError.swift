import Foundation

public enum YouTubeConfigurationError: Error, Equatable, Sendable {
    case invalidURL
    case httpStatus(Int)
    case invalidResponse
    case invalidConfiguration
    case transport
}
