import AetherEngineFeatures
import Foundation
import YouTubeKit
import YouTubeMusicKit

extension PlayerModel {
    var isYouTubeAdvancedPlayback: Bool {
        request.isYouTubePlayback && !request.isMusicPlayback && !request.isTrailer
    }

    var canSelectYouTubeAudioTracks: Bool {
        isYouTubeAdvancedPlayback && youTubeAudioSelectionAvailable
    }

    var acceptsPublishedTrackState: Bool {
        !isYouTubeAdvancedPlayback
            || (loadGeneration > 0 && committedGeneration == loadGeneration)
    }

    func adoptPublishedYouTubeTracks() {
        guard isYouTubeAdvancedPlayback else { return }
        audioTracks = engine.audioTracks
        subtitleTracks = engine.subtitleTracks
        activeAudio = engine.activeAudioTrackIndex
        activeSubtitle = engine.activeSubtitleTrackIndex
    }

    func updateYouTubeAudioSelectionAvailability() {
        let available = YouTubeAudioSelectionPolicy.isAvailable(
            isAdvancedPlayback: isYouTubeAdvancedPlayback,
            isLive: isLive,
            isCommitted: loadGeneration > 0 && committedGeneration == loadGeneration,
            isRemoteBypass: engine.videoRoute == .remoteBypass,
            canSeek: engine.canSeek
        )
        if youTubeAudioSelectionAvailable != available {
            youTubeAudioSelectionAvailable = available
            if available {
                restoreYouTubeAudioTrack()
            } else {
                lastYouTubeAudioRestoreKey = nil
            }
        }
    }

    var youTubePlaybackRates: [Double] {
        YouTubeLocalPlaybackPreferences.supportedPlaybackRates
    }

    func restoreYouTubePlaybackPreferences() {
        guard loadGeneration > 0, committedGeneration == loadGeneration else { return }
        if request.isMusicPlayback {
            if !isLive {
                setSpeed(musicPlaybackRate)
            }
            selectAutomaticYouTubeLiveCaption()
            return
        }
        guard isYouTubeAdvancedPlayback else {
            selectAutomaticYouTubeLiveCaption()
            return
        }
        if !isLive {
            setSpeed(youTubePreferences.playbackRate)
        }
        restoreYouTubeSubtitlePreference()
    }

    func selectMusicPlaybackRate(_ rate: Double) {
        guard request.isMusicPlayback, !isLive,
              youTubePlaybackRates.contains(rate) else { return }
        setSpeed(rate)
        musicPlaybackRate = rate
    }

    func selectYouTubePlaybackRate(_ rate: Double) {
        guard !isLive, youTubePlaybackRates.contains(rate) else { return }
        if request.isMusicPlayback {
            selectMusicPlaybackRate(rate)
            YouTubeLocalDataCenter.shared.updateSettings { $0.youtubeMusicPlaybackRate = rate }
            return
        }
        guard isYouTubeAdvancedPlayback else { return }
        setSpeed(rate)
        youTubePreferences.playbackRate = rate
        persistYouTubePreferences()
    }

    func restoreYouTubeAudioTrack() {
        guard canSelectYouTubeAudioTracks,
              loadGeneration > 0,
              committedGeneration == loadGeneration else { return }
        let candidates = audioTracks.map { track in
            YouTubePlaybackTrackCandidate(
                engineID: track.id,
                preference: .audio(
                    languageCode: track.language,
                    name: track.name,
                    codec: track.codec,
                    channels: track.channels,
                    isCommentary: track.isCommentary,
                    isVisualImpaired: track.isVisualImpaired
                )
            )
        }
        let preference = youTubePreferences.audioTrack
        let key = YouTubeTrackRestoreKey.make(
            generation: loadGeneration,
            preference: preference,
            candidates: candidates
        )
        guard key != lastYouTubeAudioRestoreKey else { return }
        lastYouTubeAudioRestoreKey = key
        guard let preference else {
            youTubeAudioTrackFallbackMessage = nil
            preferFrenchAudioIfAvailable()
            return
        }
        guard let match = YouTubeTrackSelectionPolicy.match(preference, in: candidates) else {
            youTubeAudioTrackFallbackMessage = L("The saved audio track is unavailable. Using the default audio track; your choice is kept for the next video.")
            preferFrenchAudioIfAvailable()
            return
        }
        youTubeAudioTrackFallbackMessage = nil
        engine.selectAudioTrack(index: match.engineID)
    }

    func selectYouTubeAudio(_ id: Int) {
        guard canSelectYouTubeAudioTracks,
              let track = audioTracks.first(where: { $0.id == id }) else { return }
        let preference = YouTubePlaybackTrackPreference.audio(
            languageCode: track.language,
            name: track.name,
            codec: track.codec,
            channels: track.channels,
            isCommentary: track.isCommentary,
            isVisualImpaired: track.isVisualImpaired
        )
        engine.selectAudioTrack(index: id)
        youTubePreferences.audioTrack = preference
        youTubeAudioTrackFallbackMessage = nil
        lastYouTubeAudioRestoreKey = nil
        persistYouTubePreferences()
    }

    func clearYouTubeAudioPreference() {
        guard canSelectYouTubeAudioTracks else { return }
        youTubePreferences.audioTrack = nil
        youTubeAudioTrackFallbackMessage = nil
        lastYouTubeAudioRestoreKey = nil
        preferFrenchAudioIfAvailable()
        persistYouTubePreferences()
    }

    func restoreYouTubeSubtitlePreference() {
        guard isYouTubeAdvancedPlayback,
              loadGeneration > 0,
              committedGeneration == loadGeneration else { return }
        let candidates = youTubeSubtitleCandidates()
        let preference = youTubePreferences.subtitleTrack
        let key = YouTubeTrackRestoreKey.make(
            generation: loadGeneration,
            preference: preference,
            candidates: candidates,
            explicit: youTubePreferences.hasExplicitSubtitlePreference,
            enabled: youTubePreferences.subtitlesEnabled
        )
        guard key != lastYouTubeSubtitleRestoreKey else { return }
        lastYouTubeSubtitleRestoreKey = key
        guard youTubePreferences.hasExplicitSubtitlePreference else {
            youTubeSubtitleTrackFallbackMessage = nil
            if isYouTubeLiveCaptionPlayback {
                selectAutomaticYouTubeLiveCaption()
            }
            return
        }
        guard youTubePreferences.subtitlesEnabled, let preference else {
            youTubeSubtitleTrackFallbackMessage = nil
            applySubtitleSelection(nil)
            return
        }
        guard let match = YouTubeTrackSelectionPolicy.match(preference, in: candidates) else {
            youTubeSubtitleTrackFallbackMessage = L("The saved subtitle track is unavailable. Subtitles are off; your choice is kept for the next video.")
            applySubtitleSelection(nil)
            return
        }
        youTubeSubtitleTrackFallbackMessage = nil
        applySubtitleSelection(match.engineID)
    }

    func selectYouTubeSubtitle(_ id: Int?) {
        guard isYouTubeAdvancedPlayback else { return }
        if let id {
            guard let candidate = youTubeSubtitleCandidates().first(where: { $0.engineID == id }) else {
                return
            }
            applySubtitleSelection(id)
            youTubePreferences.subtitleTrack = candidate.preference
            youTubePreferences.hasExplicitSubtitlePreference = true
            youTubePreferences.subtitlesEnabled = true
        } else {
            applySubtitleSelection(nil)
            youTubePreferences.subtitleTrack = nil
            youTubePreferences.hasExplicitSubtitlePreference = true
            youTubePreferences.subtitlesEnabled = false
        }
        youTubeSubtitleTrackFallbackMessage = nil
        lastYouTubeSubtitleRestoreKey = nil
        persistYouTubePreferences()
    }

    func clearYouTubeSubtitlePreference() {
        guard isYouTubeAdvancedPlayback else { return }
        youTubePreferences.subtitleTrack = nil
        youTubePreferences.hasExplicitSubtitlePreference = false
        youTubePreferences.subtitlesEnabled = false
        youTubeSubtitleTrackFallbackMessage = nil
        lastYouTubeSubtitleRestoreKey = nil
        applySubtitleSelection(nil)
        if isYouTubeLiveCaptionPlayback {
            selectAutomaticYouTubeLiveCaption()
        }
        persistYouTubePreferences()
    }

    private func youTubeSubtitleCandidates() -> [YouTubePlaybackTrackCandidate] {
        if isYouTubeLiveCaptionPlayback {
            return youtubeLiveCaptionRegistrations.sorted { $0.key < $1.key }.map { id, registration in
                YouTubePlaybackTrackCandidate(
                    engineID: id,
                    preference: .caption(registration.track)
                )
            }
        }
        return request.youtubeCaptionTracks.compactMap { track in
            let name = youtubeCaptionName(track)
            let matches = subtitleTracks.filter { candidate in
                candidate.isExternal
                    && candidate.name == name
                    && candidate.language?.lowercased() == track.languageCode.lowercased()
            }
            guard matches.count == 1 else { return nil }
            return YouTubePlaybackTrackCandidate(
                engineID: matches[0].id,
                preference: .caption(track)
            )
        }
    }

    private func persistYouTubePreferences() {
        let preferences = youTubePreferences
        YouTubeLocalDataCenter.shared.updatePlaybackPreferences { $0 = preferences }
    }
}
