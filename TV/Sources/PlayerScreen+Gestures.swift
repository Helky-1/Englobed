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
        guard panel == nil else { return }
        if channelBrowserOpen { closeChannelBrowser() }
        shown = true
        if let target { focus = target }
        wake()
    }

    func hide() {
        guard !hasOpenPanel else { return }
        hideTask?.cancel()
        shown = false
        focus = .surface
    }

    /// Hides the controls a few seconds after the last press, while the video plays.
    func wake() {
        hideTask?.cancel()
        guard !hasOpenPanel else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, !model.paused, panel == nil, model.failure == nil,
                  !model.isScrubbing, !channelBrowserOpen else { return }
            hide()
        }
    }

    func openChannelBrowser() {
        guard model.request.item.isChannel, panel == nil else { return }
        hideTask?.cancel()
        shown = false
        channelHUD = false
        channelBrowserOpen = true
    }

    func closeChannelBrowser() {
        channelBrowserOpen = false
        focus = .surface
        flashChannelHUD()
    }

    func open(_ which: PlayerPanel) {
        guard !channelBrowserOpen else { return }
        hideTask?.cancel()
        if panel == nil { panelReturnFocus = focus }
        panel = which
        focus = nil
    }

    func closePanel() {
        guard let from = panel else { return }
        let returnFocus = panelReturnFocus ?? defaultFocus(for: from)
        panelReturnFocus = nil
        panel = nil
        focus = returnFocus
        wake()
    }

    private func defaultFocus(for panel: PlayerPanel?) -> PlayerFocus? {
        switch panel {
        case .tracks: return .tracks
        case .audio: return .audio
        case .chapters: return .chapters
        case .sync: return .sync
        case .episodes: return .episodes
        case .quality: return .quality
        case .lyrics: return .lyrics
        case .speed: return .speed
        case .anime: return .anime
        case .youTubeInfo: return .youTubeInfo
        case nil: return nil
        }
    }

    func beginScrubHold(_ direction: Int) -> Bool {
        guard canScrub else { return false }
        pressHeld = true
        moveHoldEnd?.cancel()
        model.startScrub(direction)
        reveal(.bar)
        return true
    }

    func endScrubHold() {
        pressHeld = false
        model.endScrub()
        wake()
    }

    func beginSelectHold(_: Int) -> Bool {
        guard !shown, !hasOpenPanel, !model.isLive, !model.paused, model.failure == nil,
              !isRoadmapYouTubeUpNextFocused else { return false }
        heldSelect = true
        model.hold(prefs.holdRate)
        return true
    }

    func endSelectHold() {
        model.hold(nil)
    }

    func beginSwipeScrub() -> Bool {
        guard !model.isLive, model.paused, shown, focus == .bar, !hasOpenPanel, model.failure == nil,
              !model.scrubbing else { return false }
        swiping = true
        swipeSettled?.cancel()
        model.startSwipe()
        return true
    }

    func changeSwipeScrub(_ share: Double) {
        model.swipe(share)
    }

    func endSwipeScrub() {
        model.endSwipe()
        // The focus engine's own moves from the swipe can trail it; those aren't skips.
        swipeSettled = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { swiping = false }
        }
        wake()
    }

    func handleSurfaceMove(_ direction: MoveCommandDirection) {
        input()
        switch direction {
        // IPTV : pad gauche → browser chaînes (pas de skip live).
        case .left where model.request.item.isChannel:
            openChannelBrowser()
        // Autre live (Twitch / Stremio) : gauche / droite révèlent les contrôles.
        case .left where model.hasYouTubeDVRLiveRange:
            model.skipYouTubeDVR(-step)
            reveal(.bar)
        case .right where model.hasYouTubeDVRLiveRange:
            model.skipYouTubeDVR(step)
            reveal(.bar)
        case .left where model.isLive, .right where model.isLive: reveal(.play)
        case .left: if !moved(-1) { performSkip(-step) }; if prefs.showOnPauseAndSkip { reveal(.bar) }
        case .right: if !moved(1) { performSkip(step) }; if prefs.showOnPauseAndSkip { reveal(.bar) }
        // Zap ↑↓ seulement si le browser est fermé (sinon focus dans la liste).
        case .up where model.request.item.isChannel && !channelBrowserOpen: changeChannel(-1)
        case .down where model.request.item.isChannel && !channelBrowserOpen: changeChannel(1)
        default: reveal(.play)
        }
    }

    func handleSurfaceTap() {
        // Surface vidéo : besoin du geste (pas un Button) pour Select / clic Siri Remote.
        if heldSelect { heldSelect = false; return }
        input()
        reveal(.play)
    }

    func handlePlayPauseCommand() {
        input()
        model.togglePause()
        wake()
    }

    func handleExitCommand() {
        // Menu/Retour du browser : `PlayerChannelBrowser.onExitCommand`
        // (masque le rail d’abord, puis `onClose` → `closeChannelBrowser`).
        if channelBrowserOpen { return }
        if panel != nil {
            closePanel()
            return
        }
        if askingStill { close() }
        else if upNextShown && (isUpNextFocused || !shown) {
            cancelAutoplay()
        } else if sponsorBlockSkipShown && focus == .sponsorBlockSkip && !shown {
            sponsorBlockOfferFresh = false
            if let offer = model.sponsorBlockOffer {
                model.dismissSponsorBlockOffer(offer)
            }
            focus = .surface
        } else if skipShown && focus == .skip && !shown {
            offerFresh = false
            focus = .surface
        }
        else if shown && model.failure == nil { hide() }
        else { close() }
    }

}
