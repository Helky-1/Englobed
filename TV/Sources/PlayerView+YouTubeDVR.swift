import AetherEngineFeatures
import Foundation
import YouTubeKit

extension PlayerModel {
    var acceptsPublishedLiveState: Bool {
        loadGeneration > 0 && committedGeneration == loadGeneration
    }

    func restorePublishedLiveState() {
        liveState.setPosition(engine.clock.currentTime)
        liveState.setRange(engine.seekableLiveRange)
        liveState.setBehindLiveSeconds(engine.behindLiveSeconds)
        liveState.setAtLiveEdge(engine.isAtLiveEdge)
    }

    var isYouTubeDVRPlayback: Bool {
        isYouTubeAdvancedPlayback && isLive && youTubePreferences.dvrWindowSeconds != nil
    }

    var hasYouTubeDVRLiveRange: Bool {
        isYouTubeDVRPlayback && YouTubeDVRPolicy.isUsable(liveState.range)
    }

    func skipYouTubeDVR(_ seconds: Double) {
        guard let target = YouTubeDVRPolicy.seekTarget(
            position: liveState.position,
            offset: seconds,
            range: liveState.range
        ) else { return }
        seekYouTubeDVR(to: target)
    }

    func seekYouTubeDVR(to seconds: Double) {
        guard hasYouTubeDVRLiveRange,
              let target = YouTubeDVRPolicy.seekTarget(position: seconds, range: liveState.range) else {
            return
        }
        let generation = loadGeneration
        Task { [weak self] in
            guard let self, generation == self.loadGeneration, !self.stopped else { return }
            await self.engine.seek(to: target)
        }
    }

    func returnToYouTubeLive() {
        guard isYouTubeDVRPlayback else { return }
        let generation = loadGeneration
        Task { [weak self] in
            guard let self, generation == self.loadGeneration, !self.stopped else { return }
            await self.engine.seekToLiveEdge()
        }
    }
}
