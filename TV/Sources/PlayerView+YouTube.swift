import AetherEngineFeatures
import Foundation
import YouTubeKit

extension PlayerModel {
    var youtubeQualityFormats: [YouTubeProgressiveFormat] {
        var seen: Set<Int> = []
        return request.youtubeProgressiveFormats.filter { format in
            guard let itag = format.itag else { return false }
            return seen.insert(itag).inserted
        }
    }

    var youtubeQualityShortLabel: String {
        guard let itag = request.youtubeItag else { return L("Auto") }
        guard let format = request.youtubeProgressiveFormats.first(where: { $0.itag == itag }) else {
            return "itag \(itag)"
        }
        return youtubeQualityLabel(format)
    }

    func youtubeQualityLabel(_ format: YouTubeProgressiveFormat) -> String {
        if let label = format.qualityLabel, !label.isEmpty { return label }
        if let height = format.height, height > 0 { return "\(height)p" }
        return format.id
    }

    func selectYouTubeQuality(itag: Int?) async {
        guard !reloadingQuality, request.isYouTubePlayback, !isLive, !stopped,
              request.youtubeItag != itag,
              let videoID = request.resolvedYouTubeVideoID else { return }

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
            let stream = try await YouTube.resolve(videoID: videoID, itag: itag)
            guard !Task.isCancelled, !stopped, generation == loadGeneration else {
                resetYouTubeQualityChange(generation: generation)
                return
            }
            guard let scheme = stream.url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                failYouTubeQualityChange(
                    generation: generation,
                    message: L("This version has no address to play.")
                )
                return
            }

            var source = request.source
            source.path = stream.url.absoluteString
            source.requiredHttpHeaders = stream.httpHeaders.isEmpty ? nil : stream.httpHeaders
            source.isInfiniteStream = stream.isLive ? true : nil
            request.source = source
            request.youtubeCaptionTracks = stream.captionTracks
            if !stream.progressiveFormats.isEmpty {
                request.youtubeProgressiveFormats = stream.progressiveFormats
            }
            request.youtubeItag = itag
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
