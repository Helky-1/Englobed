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

    func updateScrubTarget(_ value: Double?, generation: UInt64? = nil) {
        let previous = scrubState.target
        scrubState.setTarget(value)
        if let value {
            wantPreview(value, generation: generation)
        } else if previous != nil {
            endPreviews()
        }
    }

    func invalidatePreviewRequests() {
        previewRequestID &+= 1
        previewWanted = nil
        previewWantedGeneration = nil
    }

    /// The scrub is over: its frame goes, and the engine closes the decoders that made the frames,
    /// which on a 4K title cost 100 to 160 MB each.
    func endPreviews() {
        invalidatePreviewRequests()
        scrubState.setPreview(nil)
        guard !stopped else {
            previewReleaseRequested = false
            previewTask?.cancel()
            previewTask = nil
            previewWorkerID &+= 1
            return
        }
        previewReleaseRequested = true
        startPreviewWorkerIfNeeded()
    }

    /// Asks the engine for a frame at `seconds`; while one is being made, only the latest ask waits.
    func wantPreview(_ seconds: Double, generation: UInt64? = nil) {
        let expectedGeneration = generation ?? loadGeneration
        // From the engine where it holds the bytes, else the server's trickplay; else the time alone.
        guard !stopped, !isCancellingGestures, expectedGeneration == loadGeneration,
              scrubPreviews, engine.supportsCacheBackedStills || trickplay != nil else { return }
        previewRequestID &+= 1
        previewWanted = seconds
        previewWantedGeneration = expectedGeneration
        startPreviewWorkerIfNeeded()
    }

    func startPreviewWorkerIfNeeded() {
        guard !stopped, previewTask == nil else { return }
        previewWorkerID &+= 1
        let workerID = previewWorkerID
        previewTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.isPreviewWorkerCurrent(workerID) {
                if self.previewReleaseRequested {
                    self.previewReleaseRequested = false
                    await self.engine.releaseScrubPreviewDecoders()
                    continue
                }
                guard let seconds = self.previewWanted, let generation = self.previewWantedGeneration else {
                    self.previewTask = nil
                    return
                }
                let requestID = self.previewRequestID
                self.previewWanted = nil
                self.previewWantedGeneration = nil
                let image = await self.picture(at: seconds)
                guard self.isPreviewWorkerCurrent(workerID) else { return }
                if requestID == self.previewRequestID, generation == self.loadGeneration,
                   !self.stopped, !self.isCancellingGestures, self.scrubState.target != nil,
                   let image {
                    self.scrubState.setPreview(image)
                }
            }
        }
    }

    func isPreviewWorkerCurrent(_ workerID: UInt64) -> Bool {
        previewTask != nil && previewWorkerID == workerID
    }

    func nextGestureID() -> UInt64 {
        gestureIDCounter &+= 1
        return gestureIDCounter
    }

    /// Scrubs while left or right is held, faster the longer it's held: 10x, then 30x after
    /// 1.5 s, 60x after 3 s and 120x from 5 s. Letting go seeks there once.
    /// Asking again in the same direction carries on; the other way turns round from where it got to.
    func startScrub(_ direction: Int, gestureID: UInt64) {
        guard !stopped, !isCancellingGestures else { return }
        if scrubTask != nil && scrubDirection == direction {
            scrubGestureID = gestureID
            return
        }
        scrubTask?.cancel()
        scrubDirection = direction
        let generation = loadGeneration
        scrubGeneration = generation
        scrubGestureID = gestureID
        isScrubbing = true
        invalidatePreviewRequests()
        updateScrubTarget(scrubState.target ?? position, generation: generation)
        let tick = 0.2
        scrubTask = Task { [weak self] in
            var held = 0.0
            while !Task.isCancelled {
                guard let self, !self.stopped, !self.isCancellingGestures,
                      generation == self.loadGeneration, self.scrubGeneration == generation,
                      self.scrubGestureID != nil else { return }
                let rate: Double = held < 1.5 ? 10 : held < 3 ? 30 : held < 5 ? 60 : 120
                self.scrubState.setSpeed(direction * Int(rate))
                let next = (self.scrubState.target ?? self.position) + Double(direction) * rate * tick
                self.updateScrubTarget(min(max(next, 0), max(self.duration - 1, 0)), generation: generation)
                held += tick
                try? await Task.sleep(for: .milliseconds(Int(tick * 1000)))
            }
        }
    }

    func endScrub(gestureID: UInt64) {
        guard scrubGestureID == gestureID else { return }
        scrubTask?.cancel()
        scrubTask = nil
        scrubDirection = 0
        let target = scrubState.target
        let generation = scrubGeneration
        scrubGeneration = nil
        scrubGestureID = nil
        if let target, let generation { seek(to: target, generation: generation) }
        if swipeGestureID == nil { updateScrubTarget(nil) }
        scrubState.setSpeed(0)
        isScrubbing = swipeGestureID != nil
    }

    // MARK: Swiping while paused

    /// A swipe across the remote while paused: the whole surface is a quarter of the video,
    /// and never less than two minutes, so a few quick swipes cross any of it.
    func startSwipe(gestureID: UInt64) {
        guard !stopped, !isCancellingGestures else { return }
        isScrubbing = true
        let generation = loadGeneration
        swipeGeneration = generation
        swipeGestureID = gestureID
        swipeFrom = scrubState.target ?? position
        invalidatePreviewRequests()
        updateScrubTarget(swipeFrom, generation: generation)
    }

    func swipe(_ share: Double, gestureID: UInt64) {
        guard !stopped, !isCancellingGestures, swipeGestureID == gestureID,
              let generation = swipeGeneration, generation == loadGeneration, let swipeFrom else { return }
        let span = max(duration / 4, 120)
        updateScrubTarget(min(max(swipeFrom + share * span, 0), max(duration - 1, 0)), generation: generation)
    }

    /// Lifting the finger seeks there once; playback stays paused.
    func endSwipe(gestureID: UInt64) {
        guard swipeGestureID == gestureID else { return }
        let target = scrubState.target
        let generation = swipeGeneration
        swipeFrom = nil
        swipeGeneration = nil
        swipeGestureID = nil
        if let target, let generation { seek(to: target, generation: generation) }
        if scrubGestureID == nil { updateScrubTarget(nil) }
        isScrubbing = scrubGestureID != nil
    }

    @discardableResult
    func advanceLoadGeneration() -> UInt64 {
        loadGeneration &+= 1
        invalidateSeek()
        cancelScrubAndSwipe(refreshSkip: false)
        return loadGeneration
    }

    func cancelScrub(gestureID: UInt64, refreshSkip: Bool = true) {
        guard scrubGestureID == gestureID else { return }
        let wasCancellingGestures = isCancellingGestures
        isCancellingGestures = true
        defer { isCancellingGestures = wasCancellingGestures }
        scrubTask?.cancel()
        scrubTask = nil
        scrubDirection = 0
        scrubGeneration = nil
        scrubGestureID = nil
        scrubState.setSpeed(0)
        clearSharedGestureStateIfNeeded()
        if refreshSkip { refreshSkipCursor() }
    }

    func cancelSwipe(gestureID: UInt64, refreshSkip: Bool = true) {
        guard swipeGestureID == gestureID else { return }
        let wasCancellingGestures = isCancellingGestures
        isCancellingGestures = true
        defer { isCancellingGestures = wasCancellingGestures }
        swipeGeneration = nil
        swipeGestureID = nil
        swipeFrom = nil
        clearSharedGestureStateIfNeeded()
        if refreshSkip { refreshSkipCursor() }
    }

    private func clearSharedGestureStateIfNeeded() {
        guard scrubGestureID == nil, swipeGestureID == nil else {
            isScrubbing = true
            return
        }
        let hadPreview = scrubState.target != nil || scrubState.preview != nil || previewTask != nil
        invalidatePreviewRequests()
        scrubState.clear()
        if hadPreview { endPreviews() }
        isScrubbing = false
    }

    func cancelScrubAndSwipe(refreshSkip: Bool = true) {
        isCancellingGestures = true
        defer { isCancellingGestures = false }
        scrubTask?.cancel()
        scrubTask = nil
        scrubDirection = 0
        scrubGeneration = nil
        scrubGestureID = nil
        swipeGeneration = nil
        swipeGestureID = nil
        swipeFrom = nil
        let hadPreview = scrubState.target != nil || scrubState.preview != nil || previewTask != nil
        invalidatePreviewRequests()
        scrubState.clear()
        if hadPreview { endPreviews() }
        isScrubbing = false
        if heldRate != nil { hold(nil) }
        if refreshSkip { refreshSkipCursor() }
    }

    func seek(to seconds: Double) {
        seek(to: seconds, generation: loadGeneration)
    }

    func seek(to seconds: Double, generation: UInt64) {
        guard !stopped, !isCancellingGestures, generation == loadGeneration else { return }
        let target = min(max(seconds, 0), max(duration - 1, 0))
        scheduleSeek(generation: generation) { engine in
            await engine.seek(to: target)
        }
        rawPosition = target
        clock.setPosition(target, force: true)
        refreshSkipCursor()
    }

    func scheduleSeek(generation: UInt64, operation: @escaping PlayerSeekOperation) {
        guard !stopped, !isCancellingGestures, generation == loadGeneration else { return }
        seekRequestID &+= 1
        pendingSeekGeneration = generation
        pendingSeekOperation = operation
        startSeekWorkerIfNeeded()
    }

    func startSeekWorkerIfNeeded() {
        guard seekTask == nil else { return }
        seekWorkerID &+= 1
        let workerID = seekWorkerID
        seekTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.isSeekWorkerCurrent(workerID) {
                guard let operation = self.pendingSeekOperation,
                      let generation = self.pendingSeekGeneration else {
                    self.seekTask = nil
                    self.engagedSeekRequestID = nil
                    return
                }
                let requestID = self.seekRequestID
                self.pendingSeekOperation = nil
                self.pendingSeekGeneration = nil
                guard !Task.isCancelled,
                      self.isCurrentSeekRequest(requestID, generation: generation) else { continue }
                self.engagedSeekRequestID = requestID
                await operation(self.engine)
                guard self.isSeekWorkerCurrent(workerID) else { return }
                self.engagedSeekRequestID = nil
            }
        }
    }

    func isSeekWorkerCurrent(_ workerID: UInt64) -> Bool {
        seekTask != nil && seekWorkerID == workerID
    }

    func isCurrentSeekRequest(_ requestID: UInt64, generation: UInt64) -> Bool {
        seekRequestID == requestID && generation == loadGeneration && !stopped && !isCancellingGestures
    }

    func invalidateSeek() {
        seekRequestID &+= 1
        pendingSeekOperation = nil
        pendingSeekGeneration = nil
        guard engagedSeekRequestID == nil else { return }
        seekTask?.cancel()
        seekTask = nil
        seekWorkerID &+= 1
    }

    func setSpeed(_ value: Double) {
        speed = value
        engine.setRate(Float(heldRate ?? value))
    }

    func beginHold(_ rate: Double, gestureID: UInt64) {
        selectHoldGestureID = gestureID
        hold(rate)
    }

    func endHold(gestureID: UInt64) {
        guard selectHoldGestureID == gestureID else { return }
        selectHoldGestureID = nil
        hold(nil)
    }

    func hold(_ rate: Double?) {
        if rate == nil { selectHoldGestureID = nil }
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
