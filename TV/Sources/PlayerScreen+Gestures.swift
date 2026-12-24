import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
// MARK: - Gestures / chrome visibility

extension PlayerChrome {
    // MARK: Showing and hiding

    /// Shows the controls, focusing `target` where given.
    func reveal(_ target: PlayerFocus?) {
        if channelBrowserOpen { closeChannelBrowser() }
        shown = true
        if let target { focus = target }
        wake()
    }

    func hide() {
        hideTask?.cancel()
        shown = false
        focus = .surface
    }

    /// Hides the controls a few seconds after the last press, while the video plays.
    func wake() {
        hideTask?.cancel()
        guard !channelBrowserOpen else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, !model.paused, panel == nil, model.failure == nil,
                  !model.isScrubbing, !channelBrowserOpen else { return }
            hide()
        }
    }

    func openChannelBrowser() {
        guard model.request.item.isChannel else { return }
        hideTask?.cancel()
        shown = false
        panel = nil
        channelHUD = false
        channelBrowserOpen = true
    }

    func closeChannelBrowser() {
        channelBrowserOpen = false
        focus = .surface
        flashChannelHUD()
    }

    func open(_ which: PlayerPanel) {
        hideTask?.cancel()
        panel = which
    }

    func closePanel() {
        let from = panel
        panel = nil
        switch from {
        case .tracks: focus = .tracks
        case .audio: focus = .audio
        case .chapters: focus = .chapters
        case .sync: focus = .sync
        case .episodes: focus = .episodes
        case .quality: focus = .quality
        case .lyrics: focus = .lyrics
        case .speed: focus = .speed
        case .anime: focus = .anime
        case .youTubeInfo: focus = .youTubeInfo
        case nil: break
        }
        wake()
    }

}
