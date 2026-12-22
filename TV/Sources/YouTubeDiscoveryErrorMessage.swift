import YouTubeKit

enum YouTubeDiscoveryErrorMessage {
    static func text(for error: Error) -> String {
        guard let youtubeError = error as? YouTubeError else {
            return L("YouTube discovery is unavailable. Try again later.")
        }
        switch youtubeError {
        case .httpStatus(429):
            return L("Too many requests. Try again shortly.")
        case .transport:
            return L("Could not connect to YouTube. Check your network and try again.")
        case .invalidResponse:
            return L("YouTube returned an invalid response. Try again.")
        default:
            return L("YouTube discovery is unavailable. Try again later.")
        }
    }
}
