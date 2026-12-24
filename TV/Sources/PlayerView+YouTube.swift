import AetherEngineFeatures
import Foundation
import YouTubeKit

extension PlayerModel {
    func isPlayableYouTubeManifest(_ url: URL) -> Bool {
        request.isYouTubePlayback && request.youtubeUsesLocalManifest && url.scheme?.lowercased() == "file"
    }

    @discardableResult
    func scheduleYouTubeClientFailover(message: String) -> Bool {
        guard request.isYouTubePlayback, !stopped, !request.youtubeClientName.isEmpty else {
            return false
        }
        if let resolutionID = request.youtubeResolutionID {
            let safeMessage = YouTubeDiagnosticsStore.redacted(message)
            YouTubeDiagnosticsStore.shared.record(
                stage: "client.failover",
                resolutionID: resolutionID,
                videoID: request.resolvedYouTubeVideoID?.rawValue,
                clientName: request.youtubeClientName,
                message: safeMessage
            )
            YouTubeDiagnosticsStore.shared.record(YouTubePlaybackAttempt(
                resolutionID: resolutionID,
                clientName: request.youtubeClientName,
                endpoint: YouTubeResolver.playerEndpoint,
                succeeded: false,
                error: .engine(safeMessage),
                requestedMaximumHeight: request.youtubeMaximumHeight,
                selectedHeight: request.selectedYouTubeQuality?.height,
                kind: request.youtubeStreamKind
            ))
        }
        if !youtubeEngineFailedClientNames.contains(request.youtubeClientName) {
            youtubeEngineFailedClientNames.append(request.youtubeClientName)
        }
        loadGeneration &+= 1
        loadTask?.cancel()
        startupWatch?.cancel()
        startupWatch = nil
        recoveryTask?.cancel()
        waiting = true
        failure = nil
        finished = false
        recoveryTask = Task { [weak self] in
            await self?.retryYouTubePlayback(isAutomatic: true)
        }
        return true
    }

    var youtubeQualityOptions: [YouTubeQualityOption] {
        YouTubePlaybackPolicy.visibleQualityOptions(in: request.youtubeQualityOptions)
    }

    var youtubeQualityShortLabel: String {
        guard let selected = request.selectedYouTubeQuality else {
            return request.youtubeMaximumHeight == nil ? L("Auto") : L("Unknown")
        }
        let label = youtubeQualityLabel(selected)
        if request.youtubeMaximumHeight == nil {
            return L("Auto (%@)", label)
        }
        return label
    }

    var youtubeQualitySelectionDetail: String {
        let requested = request.youtubeMaximumHeight.map { "\($0)p" } ?? L("Auto")
        let selected: String
        if let quality = request.selectedYouTubeQuality {
            selected = youtubeQualityLabel(quality)
        } else if request.youtubeMaximumHeight == nil, request.youtubeStreamKind == .hls {
            selected = L("Adaptive")
        } else {
            selected = L("Unknown")
        }
        return L("Requested: %@ · Selected: %@", requested, selected)
    }

    func youtubeQualityLabel(_ quality: YouTubeQualityOption) -> String {
        if let label = quality.qualityLabel, !label.isEmpty { return label }
        if let height = quality.height, height > 0 { return "\(height)p" }
        return L("Unknown")
    }

    func selectYouTubeQuality(maximumHeight: Int?) async {
        guard !reloadingQuality, request.isYouTubePlayback, !isLive, !stopped,
              request.youtubeMaximumHeight != maximumHeight,
              let videoID = request.resolvedYouTubeVideoID else { return }

        youtubeEngineFailedClientNames = []
        let generation = loadGeneration &+ 1
        loadGeneration = generation
        let startMs: Double
        if started {
            startMs = rawPosition * 1_000
        } else {
            startMs = request.startMs ?? 0
        }
        let resumePlaying = !paused
        reloadingQuality = true
        failure = nil
        finished = false
        waiting = true
        loadTask?.cancel()

        do {
            let stream = try await YouTube.resolve(videoID: videoID, maximumHeight: maximumHeight)
            guard !Task.isCancelled, !stopped, generation == loadGeneration else {
                resetYouTubeQualityChange(generation: generation)
                return
            }
            guard stream.hasPlayableURL else {
                failYouTubeQualityChange(
                    generation: generation,
                    message: L("This version has no address to play.")
                )
                return
            }

            request.apply(youtube: stream)
            request.startMs = startMs
            var options = makeLoadOptions()
            options.autoplay = resumePlaying
            reloadingQuality = true
            beginLoad(url: stream.url, options: options, reportStart: false)
        } catch {
            guard !Task.isCancelled, !stopped, generation == loadGeneration else {
                resetYouTubeQualityChange(generation: generation)
                return
            }
            AppLog.warn("youtube", "quality change failed: \(error.localizedDescription)")
            failYouTubeQualityChange(
                generation: generation,
                message: L("This YouTube video didn't play.")
            )
        }
    }

    private func resetYouTubeQualityChange(generation: UInt64) {
        guard generation == loadGeneration, !stopped else { return }
        reloadingQuality = false
        waiting = false
    }

    private func failYouTubeQualityChange(generation: UInt64, message: String) {
        guard generation == loadGeneration, !stopped else { return }
        if started { request.startMs = rawPosition * 1_000 }
        reloadingQuality = false
        waiting = false
        engine.pause()
        failure = message
    }
}
