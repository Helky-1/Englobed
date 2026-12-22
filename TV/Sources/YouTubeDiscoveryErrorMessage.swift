import YouTubeKit

enum YouTubeDiscoveryErrorMessage {
    static func text(for error: Error) -> String {
        guard let youtubeError = error as? YouTubeError else {
            return L("YouTube discovery is unavailable. Try again later.")
        }
        switch youtubeError {
        case .httpStatus(429):
            return L("Too many requests. Try again shortly.")
        case .httpStatus(400), .httpStatus(403):
            return L("YouTube rejected this request. Try another section or try again later.")
        case .httpStatus(let status):
            return L("YouTube returned HTTP %ld. Try again later.", status)
        case .transport:
            return L("Could not connect to YouTube. Check your network and try again.")
        case .invalidResponse:
            return L("YouTube returned an invalid response. Try again.")
        default:
            return L("YouTube discovery is unavailable. Try again later.")
        }
    }
}
