public protocol YouTubePlaybackReporting: Sendable {
    func record(_ attempt: YouTubePlaybackAttempt)
    func record(event: YouTubeDiagnosticEvent)
}

public extension YouTubePlaybackReporting {
    func record(event: YouTubeDiagnosticEvent) {}
}
