import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
// MARK: - Scrub / tracks

extension PlayerModel {
    // MARK: Holding left or right

    var scrubbing: Bool { scrubTask != nil || isScrubbing }

    func updateScrubTarget(_ value: Double?) {
        let previous = scrubState.target
        scrubState.setTarget(value)
        if let value {
            wantPreview(value)
        } else if previous != nil {
            endPreviews()
        }
    }

    /// The scrub is over: its frame goes, and the engine closes the decoders that made the frames,
    /// which on a 4K title cost 100 to 160 MB each.
    func endPreviews() {
        scrubState.setPreview(nil)
        let engine = engine
        Task { await engine.releaseScrubPreviewDecoders() }
    }

    /// Asks the engine for a frame at `seconds`; while one is being made, only the latest ask waits.
    func wantPreview(_ seconds: Double) {
        // From the engine where it holds the bytes, else the server's trickplay; else the time alone.
        guard scrubPreviews, engine.supportsCacheBackedStills || trickplay != nil else { return }
        previewWanted = seconds
        guard !previewBusy else { return }
        previewBusy = true
        Task { [weak self] in
            guard let self else { return }
            let image = await self.picture(at: seconds)
            self.previewBusy = false
            guard self.scrubState.target != nil else { return }
            if let image { self.scrubState.setPreview(image) }
            if let wanted = self.previewWanted, wanted != seconds { self.wantPreview(wanted) }
        }
    }

    /// Scrubs while left or right is held, faster the longer it's held: 10x, then 30x after
    /// 1.5 s, 60x after 3 s and 120x from 5 s. Letting go seeks there once.
    /// Asking again in the same direction carries on; the other way turns round from where it got to.
    func startScrub(_ direction: Int) {
        if scrubTask != nil && scrubDirection == direction { return }
        scrubTask?.cancel()
        scrubDirection = direction
        isScrubbing = true
        updateScrubTarget(scrubState.target ?? position)
        let tick = 0.2
        scrubTask = Task { [weak self] in
            var held = 0.0
            while !Task.isCancelled {
                guard let self else { return }
                let rate: Double = held < 1.5 ? 10 : held < 3 ? 30 : held < 5 ? 60 : 120
                self.scrubState.setSpeed(direction * Int(rate))
                let next = (self.scrubState.target ?? self.position) + Double(direction) * rate * tick
                self.updateScrubTarget(min(max(next, 0), max(self.duration - 1, 0)))
                held += tick
                try? await Task.sleep(for: .milliseconds(Int(tick * 1000)))
            }
        }
    }

    func endScrub() {
        scrubTask?.cancel()
        scrubTask = nil
        scrubDirection = 0
        if let target = scrubState.target { seek(to: target) }
        updateScrubTarget(nil)
        scrubState.setSpeed(0)
        isScrubbing = false
    }

    // MARK: Swiping while paused

    /// A swipe across the remote while paused: the whole surface is a quarter of the video,
    /// and never less than two minutes, so a few quick swipes cross any of it.
    func startSwipe() {
        isScrubbing = true
        swipeFrom = scrubState.target ?? position
        updateScrubTarget(swipeFrom)
    }

    func swipe(_ share: Double) {
        guard let swipeFrom else { return }
        let span = max(duration / 4, 120)
        updateScrubTarget(min(max(swipeFrom + share * span, 0), max(duration - 1, 0)))
    }

    /// Lifting the finger seeks there once; playback stays paused.
    func endSwipe() {
        swipeFrom = nil
        if let target = scrubState.target { seek(to: target) }
        updateScrubTarget(nil)
        isScrubbing = false
    }

    func seek(to seconds: Double) {
        let target = min(max(seconds, 0), max(duration - 1, 0))
        rawPosition = target
        clock.setPosition(target, force: true)
        refreshSkipCursor()
        Task { await engine.seek(to: target) }
    }

    func setSpeed(_ value: Double) {
        speed = value
        engine.setRate(Float(heldRate ?? value))
    }

    func hold(_ rate: Double?) {
        heldRate = rate
        engine.setRate(Float(rate ?? speed))
    }

    // MARK: Subtitle lift

    /// Keeps the subtitles above `share` of the screen's height, which the controls cover, or back
    /// to their own height at 0, sliding over the web app's 300 ms (SUBTITLE_LIFT_MS).
    func liftSubtitles(_ share: Double) {
        let target = min(max(share, 0), 0.9)
        guard abs(target - lift) > 0.001 else { return }
        liftTask?.cancel()
        let from = lift
        let start = Date()
        liftTask = Task { [weak self] in
            while !Task.isCancelled {
                let done = min(1, Date().timeIntervalSince(start) / 0.3)
                // The web app's ease, 1 - (1 - t)^3.
                let value = from + (target - from) * (1 - pow(1 - done, 3))
                self?.applyLift(value)
                if done >= 1 { return }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    func applyLift(_ value: Double) {
        lift = value
        var look = baseLook
        // Percent from the top where the bottom line sits: the higher of the user's own and the controls'.
        look.position = min(baseLook.position, 100 - value * 100)
        overlay.look = look
    }

    func setFit(_ value: Fit) {
        fit = value
        engine.videoGravity = value.gravity
        overlay.gravity = value.gravity
    }

    func skip(_ seconds: Double) {
        seek(to: position + seconds)
    }

    func selectAudio(_ id: Int) {
        if isYouTubeAdvancedPlayback {
            selectYouTubeAudio(id)
            return
        }
        engine.selectAudioTrack(index: id)
        // Kept for the show's other episodes; picking what the settings would play forgets it.
        if remember.audio, let language = LanguageCodes.normal(audioTracks.first(where: { $0.id == id })?.language) {
            let usual = LanguageCodes.normal(LanguageCodes.first(baseTracks.audioLanguages, in: audioTracks, language: \.language)?.first?.language)
            ShowPicks.shared.save(for: request.item, audio: .some(language == usual ? nil : language), subtitle: nil)
        }
    }

    /// A track named by the server's stream index, as a remote names it: the file's own streams by
    /// their index, the server's subtitle files by their place among them; below zero, no subtitles.
    func selectServerTrack(audio: Bool, index: Int) {
        if audio {
            if audioTracks.contains(where: { $0.id == index }) { selectAudio(index) }
            return
        }
        guard index >= 0 else { return selectSubtitle(nil) }
        let streams = request.source.mediaStreams ?? []
        if let stream = streams.first(where: { $0.index == index }), stream.isExternal == true {
            if let at = serverStreams().firstIndex(of: stream) { selectSubtitle(AetherEngine.externalSubtitleTrackIDBase + at) }
        } else if subtitleTracks.contains(where: { $0.id == index }) {
            selectSubtitle(index)
        }
    }

    func selectSubtitle(_ id: Int?) {
        if isYouTubeAdvancedPlayback {
            selectYouTubeSubtitle(id)
            return
        }
        applySubtitleSelection(id)
        if remember.subtitles {
            let track = id.flatMap { id in subtitleTracks.first { $0.id == id } }
            let pick: String?
            if let track {
                let language = LanguageCodes.normal(track.language) ?? ""
                let kind = SubtitleKind.of(title: track.name, forced: track.isForced, hearingImpaired: track.isHearingImpaired)
                pick = kind.map { $0 == .normal ? language : "\(language):\($0.rawValue)" } ?? language
            } else {
                pick = "off"
            }
            // Picking what the settings would show forgets the pick.
            let usual = LanguageCodes.first(baseTracks.subtitleLanguages, in: subtitleTracks, language: \.language)?.first
            let wouldShow = !["None", "OnlyForced"].contains(baseTracks.subtitleMode)
            let same = track.map { $0.id == usual?.id && wouldShow } ?? !wouldShow
            ShowPicks.shared.save(for: request.item, audio: nil, subtitle: .some(same ? nil : pick))
        }
    }

    func applySubtitleSelection(_ id: Int?) {
        let selectedLiveCaption = id.map { selectYouTubeLiveCaption($0) } ?? false
        if !selectedLiveCaption {
            cancelYouTubeLiveCaptionRefresh()
            if let id { engine.selectSubtitleTrack(index: id) } else { engine.clearSubtitle() }
        }
    }

    func emitProgress(immediate: Bool) {
        guard !request.isTrailer, !isLive else { return }
        onProgress?(position, duration, immediate)
    }

    /// Remplace la sync bibliothèque en cours (pas d’empilement à chaque tick).
    func replaceProgressSync(_ work: @escaping @MainActor () async -> Void) {
        progressSyncTask?.cancel()
        progressSyncTask = Task { @MainActor in
            await work()
        }
    }

    func stopProgressTicks() {
        progressTask?.cancel()
        progressTask = nil
    }

    func armProgressTicks() {
        stopProgressTicks()
        let generation = loadGeneration
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self, generation == self.loadGeneration, !self.stopped else { return }
                self.emitProgress(immediate: false)
            }
        }
    }

    /// Arrête la lecture et libère l’engine. Idempotent (pas de double `endPlayback`).
    /// Après un timeout live, le créneau est déjà rendu : ce `endPlayback` est un no-op.
}
