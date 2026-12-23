import Foundation
import YouTubeKit

final class YouTubeDiagnosticsStore: YouTubePlaybackReporting, @unchecked Sendable {
    static let shared = YouTubeDiagnosticsStore()

    private let lock = NSLock()
    private var attempts: [YouTubePlaybackAttempt] = []
    private var configurations: [UUID: YouTubeConfigurationSnapshot] = [:]
    private var configurationOrder: [UUID] = []
    private let attemptLimit = 60
    private let configurationLimit = 20

    func begin(resolutionID: UUID, configuration: YouTubeConfigurationSnapshot) {
        lock.lock()
        configurations[resolutionID] = configuration
        configurationOrder.append(resolutionID)
        if configurationOrder.count > configurationLimit {
            let removed = configurationOrder.removeFirst()
            configurations.removeValue(forKey: removed)
        }
        lock.unlock()
    }

    func record(_ attempt: YouTubePlaybackAttempt) {
        lock.lock()
        attempts.append(attempt)
        if attempts.count > attemptLimit {
            attempts.removeFirst(attempts.count - attemptLimit)
        }
        lock.unlock()
        let level = attempt.succeeded ? "success" : "failure"
        let poToken = attempt.poTokenRequired.map { $0 ? "yes" : "no" } ?? "unknown"
        let message = "playback client=\(attempt.clientName) endpoint=\(attempt.endpoint) result=\(level) requestedHeight=\(attempt.requestedMaximumHeight.map(String.init) ?? "auto") selectedHeight=\(attempt.selectedHeight.map(String.init) ?? "unknown") kind=\(attempt.kind?.rawValue ?? "unknown") poTokenRequired=\(poToken) error=\(attempt.error?.localizedDescription ?? "none")"
        if attempt.succeeded {
            AppLog.info("youtube", message)
        } else {
            AppLog.warn("youtube", message)
        }
    }

    func snapshot() -> YouTubeDiagnosticSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard let last = attempts.last, let configuration = configurations[last.resolutionID] else {
            return nil
        }
        let resolutionAttempts = attempts.filter { $0.resolutionID == last.resolutionID }
        return YouTubeDiagnosticSnapshot(
            configuration: configuration,
            attempts: resolutionAttempts
        )
    }
}
