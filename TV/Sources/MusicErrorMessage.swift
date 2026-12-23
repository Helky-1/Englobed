import YouTubeMusicKit

enum MusicErrorMessage {
    static func text(for error: Error) -> String {
        guard let musicError = error as? MusicError else {
            return L("YouTube Music is unavailable. Try again later.")
        }
        switch musicError {
        case .invalidResponse:
            return L("YouTube Music returned an invalid response. Try again.")
        case .httpStatus(let status):
            return L("YouTube Music returned HTTP %ld. Try again later.", status)
        case .transport:
            return L("Could not connect to YouTube Music. Check your network and try again.")
        case .cancelled:
            return L("The YouTube Music request was cancelled.")
        case .emptyFeed:
            return L("YouTube Music returned no content. Try again later.")
        case .notFound:
            return L("This YouTube Music page was not found.")
        }
    }
}
