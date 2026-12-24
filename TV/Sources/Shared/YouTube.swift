import Foundation
import YouTubeKit

enum YouTube {
    struct Stream {
        let url: String
        let originalLanguage: String?
        let httpHeaders: [String: String]
    }

    private static let configurationStore = YouTubePlaybackConfigurationStore()
    private static let diagnostics = YouTubeDiagnosticsStore.shared

    static func resolve(
        videoID: YouTubeVideoID,
        maximumHeight: Int? = nil,
        recordsDiagnostic: Bool = true,
        excludedClientNames: [String] = []
    ) async throws -> YouTubeStream {
        let configuration = await configurationStore.snapshot()
        scheduleConfigurationRefresh()
        let resolutionID = UUID()
        if recordsDiagnostic {
            diagnostics.begin(resolutionID: resolutionID, configuration: configuration)
        }
        let reporter: (any YouTubePlaybackReporting)? = recordsDiagnostic ? diagnostics : nil
        let clients = YouTubePlaybackPolicy.clients(
            configuration.configuration.clients,
            excluding: excludedClientNames
        )
        let resolver = YouTubeResolver(
            clients: clients,
            reporter: reporter,
            resolutionID: resolutionID,
            localeProvider: appYouTubeInnerTubeLocaleProvider
        )
        return try await resolver.resolve(videoID: videoID, maximumHeight: maximumHeight)
    }

    static func details(videoID: YouTubeVideoID) async throws -> YouTubeVideoDetails {
        let configuration = await configurationStore.snapshot()
        scheduleConfigurationRefresh()
        let resolver = YouTubeResolver(
            clients: configuration.configuration.clients,
            localeProvider: appYouTubeInnerTubeLocaleProvider
        )
        return try await resolver.details(videoID: videoID)
    }

    static func configurationSnapshot() async -> YouTubeConfigurationSnapshot {
        await configurationStore.snapshot()
    }

    static func refreshConfiguration() async -> YouTubeConfigurationSnapshot {
        await configurationStore.refresh()
    }

    static func diagnosticSnapshot() -> YouTubeDiagnosticSnapshot? {
        diagnostics.snapshot()
    }

    static func resolve(_ videoId: String) async -> Stream? {
        guard let videoID = YouTubeVideoID(videoId) else { return nil }
        do {
            let stream = try await resolve(
                videoID: videoID,
                maximumHeight: nil,
                recordsDiagnostic: false
            )
            return Stream(
                url: stream.url.absoluteString,
                originalLanguage: stream.originalLanguage,
                httpHeaders: stream.httpHeaders
            )
        } catch is CancellationError {
            return nil
        } catch let error as YouTubeError where error == .cancelled {
            return nil
        } catch {
            AppLog.warn("youtube", YouTubeDiagnosticsStore.redacted("\(error.localizedDescription)"))
            return nil
        }
    }

    private static func scheduleConfigurationRefresh() {
        Task { await configurationStore.refreshIfNeeded() }
    }
}
