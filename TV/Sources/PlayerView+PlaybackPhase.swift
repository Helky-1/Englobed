import AetherEngineFeatures
import EnglobeDCore
import Foundation

extension PlayerModel {
    func handle(
        playbackPhase: PlaybackPhase,
        hasFirstFrame: Bool,
        gate: PlayerPlaybackEventGate
    ) {
        guard gate.accepts(playbackEventContext(for: gate)) else { return }
        let phase = livePlaybackPhase(playbackPhase)
        let phaseChanged = lastPlaybackPhase != playbackPhase
        lastPlaybackPhase = playbackPhase

        if phaseChanged {
            switch phase {
            case .playing:
                handleActualPlaybackStart(gate: gate)
            case .paused:
                setPaused(true)
            default:
                break
            }
        }
        guard gate.accepts(playbackEventContext(for: gate)) else { return }

        let nextWaiting = LivePlaybackPolicy.isWaiting(phase: phase, hasFirstFrame: hasFirstFrame)
        let becameWaiting = nextWaiting && !waiting
        let leftWaiting = !nextWaiting && waiting
        waiting = nextWaiting

        if becameWaiting, started, request.item.isChannel, failure == nil {
            if case .reconnecting = ZapPhaseModel.shared.phase {
                // Pastille reconnexion prioritaire sur « tampon ».
            } else {
                ZapPhaseModel.shared.set(.buffering)
            }
        }
        if phaseChanged && nextWaiting {
            armStallWatchdog()
        } else if leftWaiting {
            stallWatch?.cancel()
            stallWatch = nil
        }
        if leftWaiting, started, request.item.isChannel, ZapPhaseModel.shared.phase == .buffering {
            ZapPhaseModel.shared.set(.idle)
        }
        if hasFirstFrame, started, isLive, request.item.isChannel,
           !didLogFirstFrame, loadGeneration > 0 {
            didLogFirstFrame = true
            IPTVStore.shared.logZap(
                "first-frame",
                fields: "pipeline=\(engine.videoRoute.rawValue)"
            )
            IPTVStore.shared.endZapTrace()
        }
        if hasFirstFrame, loadGeneration > 0, !isCapturingZapFreeze {
            clearZapFreezeFrame()
        }
    }

    private func handleActualPlaybackStart(gate: PlayerPlaybackEventGate) {
        guard gate.accepts(playbackEventContext(for: gate)) else { return }
        let firstPlayback = !started
        started = true
        if firstPlayback { onPlaybackStart?() }
        guard gate.accepts(playbackEventContext(for: gate)) else { return }
        setPaused(false)
        reloadingQuality = false
        startupWatch?.cancel()
        startupWatch = nil
        stallWatch?.cancel()
        stallWatch = nil
        guard request.item.isChannel else { return }
        livePlaybackEstablished = true
        liveStableBeganAt = Date.now
        ZapPhaseModel.shared.set(.idle)
        IPTVStore.shared.notePlaybackSuccess(
            channelId: request.item.id,
            owner: request.iptvPlaybackOwner
        )
        IPTVStore.shared.logZap(
            "playing",
            fields: "pipeline=\(engine.videoRoute.rawValue)"
        )
        if !didLogFirstFrame, engine.hasFirstFrameReadyForDisplay {
            didLogFirstFrame = true
            IPTVStore.shared.logZap(
                "first-frame",
                fields: "pipeline=\(engine.videoRoute.rawValue)"
            )
            IPTVStore.shared.endZapTrace()
        }
        if engine.hasFirstFrameReadyForDisplay, !isCapturingZapFreeze {
            clearZapFreezeFrame()
        }
    }

    func livePlaybackPhase(_ phase: PlaybackPhase) -> LivePlaybackPhase {
        switch phase {
        case .idle: return .idle
        case .loading: return .loading
        case .playing: return .playing
        case .paused: return .paused
        case .seeking: return .seeking
        case .rebuffering: return .rebuffering
        case .stalled(let reconnecting): return .stalled(reconnecting: reconnecting)
        case .ended: return .ended
        case .error: return .failed
        }
    }
}
