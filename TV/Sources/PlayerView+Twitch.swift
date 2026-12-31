import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
// MARK: - Twitch quality / ads

extension PlayerModel {
    var twitchQualityShortLabel: String {
        let quality = twitchQualities.first { $0.id == selectedTwitchQualityID }
        if quality?.isAuto == true { return L("Auto") }
        if quality?.isAudioOnly == true { return L("Audio only") }
        return quality?.shortLabel ?? L("Auto")
    }

    func selectTwitchQuality(_ quality: TwitchStreamQuality) {
        guard request.item.isTwitchStream, quality.id != selectedTwitchQualityID else { return }
        let url = quality.playlistURL ?? twitchMasterURL
        guard let url else { return }
        selectedTwitchQualityID = quality.id
        TwitchQualityPreference.save(quality: quality)
        if request.twitchMayContainAds {
            if quality.isAuto {
                twitchAdMonitorURL = twitchQualities.first(where: { !$0.isAuto && !$0.isAudioOnly })?.playlistURL
                    ?? request.twitchAdMonitorURL
            } else {
                twitchAdMonitorURL = quality.playlistURL
            }
        }
        AppLog.info("player", "twitch quality \(quality.id) host=\(url.host ?? "?")")
        reloadLive(url: url)
    }

    // MARK: Twitch ad protection (VOD-delay / Usher monitor)

    func isPlayablePlaybackURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "http" || scheme == "https" { return true }
        // Master synthétique VOD-delay (variantes HTTPS).
        return scheme == "file" && request.item.isTwitchStream && request.twitchVodDelaySeconds != nil
    }

    func configureTwitchAdProtectionAfterLoad() {
        if let delay = request.twitchVodDelaySeconds, delay > 0 {
            stopTwitchAdMonitor(restoreVolume: true)
            didSeekTwitchVodDelay = false
            adBlock.setDelayMode(enabled: true, seconds: Int(delay.rounded()))
            seekTwitchVodDelayIfNeeded(duration: duration, generation: loadGeneration)
            return
        }
        adBlock.setDelayMode(enabled: false)
        startTwitchAdMonitorIfNeeded()
    }

    func seekTwitchVodDelayIfNeeded(duration: Double, generation: UInt64) {
        guard generation > 0, generation == loadGeneration, committedGeneration == generation,
              !isCancellingGestures, let delay = request.twitchVodDelaySeconds, delay > 0,
              !didSeekTwitchVodDelay, !stopped else { return }
        guard duration >= TwitchLiveVodResolver.minimumVodDurationSeconds else { return }
        let target = max(0, duration - delay)
        didSeekTwitchVodDelay = true
        AppLog.info("player", "twitch vod-delay seek target=\(Int(target))s delay=\(Int(delay))s")
        seek(to: target, generation: generation)
    }

    func startTwitchAdMonitorIfNeeded() {
        guard request.twitchMayContainAds, let url = twitchAdMonitorURL else {
            stopTwitchAdMonitor(restoreVolume: true)
            return
        }
        adMonitorTask?.cancel()
        let headers = request.source.requiredHttpHeaders ?? [:]
        adMonitorTask = Task { [weak self] in
            let stream = TwitchAdMonitor.events(mediaPlaylistURL: url, headers: headers)
            for await result in stream {
                guard let self, !Task.isCancelled, !self.stopped else { break }
                self.applyTwitchAdProbe(result)
            }
        }
    }

    func stopTwitchAdMonitor(restoreVolume: Bool) {
        adMonitorTask?.cancel()
        adMonitorTask = nil
        adBlock.clear()
        didSeekTwitchVodDelay = false
        if restoreVolume, let volume = volumeBeforeAd {
            engine.volume = volume
            volumeBeforeAd = nil
        }
    }

    func applyTwitchAdProbe(_ result: TwitchAdProbeResult) {
        let wasBlocking = adBlock.isBlocking
        adBlock.apply(result)
        if result.isPlayingAd, !wasBlocking {
            if volumeBeforeAd == nil {
                volumeBeforeAd = engine.volume
            }
            engine.volume = 0
            AppLog.info("player", "twitch ad block on roll=\(result.rollType ?? "?")")
        } else if !result.isPlayingAd, wasBlocking {
            if let volume = volumeBeforeAd {
                engine.volume = volume
                volumeBeforeAd = nil
            } else {
                engine.volume = 1
            }
            AppLog.info("player", "twitch ad block off")
        }
    }

}
