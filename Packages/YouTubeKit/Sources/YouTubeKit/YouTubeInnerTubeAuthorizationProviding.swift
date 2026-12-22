import Foundation

public protocol YouTubeInnerTubeAuthorizationProviding: Sendable {
    func innerTubeAuthorization() async throws -> YouTubeInnerTubeAuthorization?
}
