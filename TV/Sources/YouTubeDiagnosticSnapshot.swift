import Foundation
import YouTubeKit

struct YouTubeDiagnosticSnapshot: Equatable {
    let configuration: YouTubeConfigurationSnapshot
    let attempts: [YouTubePlaybackAttempt]

    var lastAttempt: YouTubePlaybackAttempt? { attempts.last }
    var clientName: String? { lastAttempt?.clientName }
    var requestedMaximumHeight: Int? { lastAttempt?.requestedMaximumHeight }
    var selectedHeight: Int? { lastAttempt?.selectedHeight }
    var kind: YouTubeStreamKind? { lastAttempt?.kind }
    var error: YouTubeError? { lastAttempt?.error }
}
