import AetherEngineFeatures
import Foundation
import YouTubeKit

struct YouTubeLiveCaptionRegistration {
    var track: YouTubeCaptionTrack
    let fileURL: URL
    var httpHeaders: [String: String]
}

extension PlayerModel {
    var isYouTubeLiveCaptionPlayback: Bool {
        isLive && request.isYouTubePlayback && !request.isMusicPlayback && !request.isTrailer
    }

    func resetYouTubeLiveCaptions() {
        cancelYouTubeLiveCaptionRefresh()
        youtubeLiveCaptionRegistrations.removeAll()
        if let directory = youtubeLiveCaptionDirectoryURL {
            try? FileManager.default.removeItem(at: directory)
        }
        youtubeLiveCaptionDirectoryURL = nil
    }

    func registerYouTubeLiveCaptions() {
        guard isYouTubeLiveCaptionPlayback, youtubeLiveCaptionRegistrations.isEmpty else { return }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("youtube-live-captions-\(request.id.uuidString)", isDirectory: true)
        youtubeLiveCaptionDirectoryURL = directory
        for (index, track) in request.youtubeCaptionTracks.enumerated() {
            let fileURL = directory.appendingPathComponent("\(index).vtt")
            let info = engine.addExternalSubtitleTrack(
                ExternalSubtitleTrack(
                    url: fileURL,
                    name: youtubeCaptionName(track),
                    language: track.languageCode,
                    httpHeaders: [:],
                    formatHint: "vtt"
                )
            )
            youtubeLiveCaptionRegistrations[info.id] = YouTubeLiveCaptionRegistration(
                track: track,
                fileURL: fileURL,
                httpHeaders: request.source.requiredHttpHeaders ?? [:]
            )
        }
    }

    func selectAutomaticYouTubeLiveCaption() {
        let tracks = request.youtubeCaptionTracks
        guard let index = YouTubeLiveCaptionPolicy.automaticTrackIndex(
            in: tracks,
            preferredLanguage: youTubeCaptionLanguage,
            isEnabled: youTubeLiveCaptionsEnabled
        ), tracks.indices.contains(index),
              let registration = youtubeLiveCaptionRegistrations.first(where: {
                  $0.value.track == tracks[index]
              }) else {
            return
        }
        selectYouTubeLiveCaption(registration.key)
    }

    @discardableResult
    func selectYouTubeLiveCaption(_ id: Int) -> Bool {
        guard isYouTubeLiveCaptionPlayback,
              youtubeLiveCaptionRegistrations[id] != nil else {
            return false
        }
        cancelYouTubeLiveCaptionRefresh()
        engine.clearSubtitle()
        let generation = loadGeneration
        youtubeLiveCaptionTask = Task { [weak self] in
            await self?.refreshYouTubeLiveCaption(id: id, generation: generation)
        }
        return true
    }

    func cancelYouTubeLiveCaptionRefresh() {
        youtubeLiveCaptionTask?.cancel()
        youtubeLiveCaptionTask = nil
    }

    private func refreshYouTubeLiveCaption(id: Int, generation: UInt64) async {
        let fetcher = YouTubeLiveCaptionFetcher()
        var didRenewURL = false
        var didLogFailure = false
        while !Task.isCancelled, !stopped, generation == loadGeneration {
            guard let registration = youtubeLiveCaptionRegistrations[id] else { return }
            do {
                let data = try await fetcher.fetch(
                    track: registration.track,
                    headers: registration.httpHeaders
                )
                guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
                try writeLiveCaptionData(data, to: registration.fileURL)
                let prepared = try await engine.prepareExternalSubtitle(id: id)
                guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
                try engine.commitExternalSubtitle(prepared)
                didRenewURL = false
                didLogFailure = false
            } catch is CancellationError {
                return
            } catch let error as YouTubeCaptionFetchError {
                if case .httpStatus(let status) = error, status == 401 || status == 403 {
                    guard !didRenewURL else {
                        if !didLogFailure {
                            AppLog.warn("youtube", "live caption URL renewal failed twice")
                        }
                        return
                    }
                    do {
                        try await renewYouTubeLiveCaption(id: id, generation: generation)
                        didRenewURL = true
                        continue
                    } catch is CancellationError {
                        return
                    } catch {
                        AppLog.warn("youtube", "live caption URL renewal failed")
                        return
                    }
                }
                if !didLogFailure {
                    AppLog.warn("youtube", "live caption refresh failed: \(error)")
                    didLogFailure = true
                }
            } catch {
                if !didLogFailure {
                    AppLog.warn("youtube", "live caption decode failed: \(error)")
                    didLogFailure = true
                }
            }
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
        }
    }

    private func writeLiveCaptionData(_ data: Data, to fileURL: URL) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    private func renewYouTubeLiveCaption(id: Int, generation: UInt64) async throws {
        guard let videoID = request.resolvedYouTubeVideoID,
              let current = youtubeLiveCaptionRegistrations[id] else {
            throw YouTubeCaptionFetchError.invalidResponse
        }
        let stream = try await YouTube.resolve(
            videoID: videoID,
            maximumHeight: nil,
            recordsDiagnostic: false
        )
        guard !Task.isCancelled, !stopped, generation == loadGeneration else { return }
        guard stream.captionTracks.contains(where: {
            $0.id == current.track.id
                && $0.translationLanguageCode == current.track.translationLanguageCode
        }) else {
            throw YouTubeCaptionFetchError.invalidResponse
        }
        request.youtubeCaptionTracks = stream.captionTracks
        for (registrationID, registration) in youtubeLiveCaptionRegistrations {
            guard let fresh = stream.captionTracks.first(where: {
                $0.id == registration.track.id
                    && $0.translationLanguageCode == registration.track.translationLanguageCode
            }) else { continue }
            youtubeLiveCaptionRegistrations[registrationID]?.track = fresh
            youtubeLiveCaptionRegistrations[registrationID]?.httpHeaders = stream.httpHeaders
        }
    }
}
