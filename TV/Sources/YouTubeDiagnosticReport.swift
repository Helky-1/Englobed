import Foundation
import YouTubeKit

enum YouTubeDiagnosticReport {
    static func text(
        diagnostic: YouTubeDiagnosticSnapshot?,
        currentConfiguration: YouTubeConfigurationSnapshot,
        journal: [YouTubeDiagnosticLogEntry] = []
    ) -> String {
        var lines = [
            L("Configuration: version %ld (%@)", currentConfiguration.configuration.version, source(currentConfiguration.source)),
        ]
        if let error = currentConfiguration.lastError {
            lines.append(L("Configuration error: %@", configurationError(error)))
        }
        if let diagnostic {
            lines.append(L("Client: %@", diagnostic.clientName ?? L("Unknown")))
            lines.append(L("Requested quality: %@", quality(diagnostic.requestedMaximumHeight)))
            lines.append(L("Selected quality: %@", selectedQuality(diagnostic)))
            lines.append(L("Stream: %@", streamKind(diagnostic.kind)))
            if let error = diagnostic.error {
                lines.append(L("Error: %@", playbackError(error)))
            }
        } else {
            lines.append(L("No YouTube playback has been diagnosed yet."))
        }
        if !journal.isEmpty {
            lines.append(L("Attempts:"))
            lines.append(contentsOf: journal.map(\.text))
        } else if let diagnostic {
            lines.append(L("Attempts:"))
            for attempt in diagnostic.attempts {
                let result = attempt.succeeded ? L("Success") : L("Failure")
                lines.append(L("%@ — %@ — %@", attempt.clientName, attempt.endpoint, result))
                lines.append(L("PO token: %@", poToken(attempt.poTokenRequired)))
                if let status = attempt.httpStatus {
                    lines.append(L("HTTP status: %ld", status))
                }
                if let error = attempt.error {
                    lines.append(L("Error: %@", playbackError(error)))
                }
            }
        }
        return lines.map { YouTubeDiagnosticsStore.redacted($0) }.joined(separator: "\n")
    }

    private static func selectedQuality(_ diagnostic: YouTubeDiagnosticSnapshot) -> String {
        if let height = diagnostic.selectedHeight {
            return "\(height)p"
        }
        if diagnostic.requestedMaximumHeight == nil, diagnostic.kind == .hls {
            return L("Adaptive")
        }
        return L("Unknown")
    }

    private static func quality(_ maximumHeight: Int?) -> String {
        maximumHeight.map { "\($0)p" } ?? L("Auto")
    }

    private static func streamKind(_ kind: YouTubeStreamKind?) -> String {
        guard let kind else { return L("Unknown") }
        switch kind {
        case .hls: return L("HLS")
        case .progressive: return L("Progressive")
        }
    }

    private static func source(_ source: YouTubeConfigurationSource) -> String {
        switch source {
        case .bundled: return L("Bundled")
        case .cache: return L("Local cache")
        case .remote: return L("GitHub Raw")
        }
    }

    private static func poToken(_ required: Bool?) -> String {
        guard let required else { return L("Not determined") }
        return required ? L("Required") : L("Not required for this response")
    }

    private static func configurationError(_ error: YouTubeConfigurationError) -> String {
        switch error {
        case .invalidURL: return L("The configuration URL is invalid.")
        case .httpStatus(let status): return L("Configuration HTTP error %ld.", status)
        case .invalidResponse: return L("The configuration response is invalid.")
        case .invalidConfiguration: return L("The configuration content is invalid.")
        case .transport: return L("The configuration request failed.")
        }
    }

    static func playbackError(_ error: YouTubeError) -> String {
        switch error {
        case .invalidVideoID: return L("The YouTube video ID is invalid.")
        case .invalidResponse: return L("YouTube returned an invalid response.")
        case .httpStatus(let status): return L("YouTube returned HTTP %ld.", status)
        case .playability(let message):
            let status = message.split(separator: ":", maxSplits: 1).first.map(String.init) ?? message
            switch status {
            case "LOGIN_REQUIRED": return L("YouTube requires a sign-in, which guest mode does not use.")
            case "UNPLAYABLE": return L("This video is unplayable with that client.")
            case "ERROR": return L("YouTube returned a playback error.")
            default: return L("YouTube playability status: %@", status)
            }
        case .noPlayableStream: return L("No playable YouTube stream was found.")
        case .transport: return L("The YouTube request failed.")
        case .engine(let message):
            if message == "startup timeout" {
                return L("Playback didn't start in time. Check the stream and try again.")
            }
            return L("AetherEngine: %@", message)
        case .cancelled: return L("The YouTube request was cancelled.")
        }
    }
}
