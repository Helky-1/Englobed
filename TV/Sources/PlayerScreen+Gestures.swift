import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
// MARK: - Gestures / chrome visibility

extension PlayerChrome {
    @ViewBuilder
    var chromeGestureLayer: some View {
        let activation = chromeActivation
        // Holding left or right scrubs, while the controls are hidden or the bar has focus.
        PressHold(
            generation: { model.loadGeneration },
            gestureID: { model.nextGestureID() },
            begin: { direction, generation, gestureID in
                beginScrubHold(direction, activation: activation, generation: generation, gestureID: gestureID)
            },
            end: { generation, gestureID in
                endScrubHold(activation: activation, generation: generation, gestureID: gestureID)
            },
            cancel: { generation, gestureID in
                cancelScrubHold(activation: activation, generation: generation, gestureID: gestureID)
            },
            onDetach: { generation, gestureID in
                detachScrubHold(activation: activation, generation: generation, gestureID: gestureID)
            }
        )
            .frame(width: 0, height: 0)

        // Holding Select on the video plays faster (Held speed) until it's let go.
        PressHold(
            presses: [.select],
            generation: { model.loadGeneration },
            gestureID: { model.nextGestureID() },
            begin: { direction, generation, gestureID in
                beginSelectHold(direction, activation: activation, generation: generation, gestureID: gestureID)
            },
            end: { generation, gestureID in
                endSelectHold(activation: activation, generation: generation, gestureID: gestureID)
            },
            cancel: { generation, gestureID in
                cancelSelectHold(activation: activation, generation: generation, gestureID: gestureID)
            },
            onDetach: { generation, gestureID in
                detachSelectHold(activation: activation, generation: generation, gestureID: gestureID)
            }
        )
            .frame(width: 0, height: 0)

        // Swiping across the remote while paused, with the bar focused, slides along it.
        SwipeScrub(
            generation: { model.loadGeneration },
            gestureID: { model.nextGestureID() },
            begin: { generation, gestureID in
                beginSwipeScrub(activation: activation, generation: generation, gestureID: gestureID)
            },
            change: { share, generation, gestureID in
                changeSwipeScrub(share, activation: activation, generation: generation, gestureID: gestureID)
            },
            end: { generation, gestureID in
                endSwipeScrub(activation: activation, generation: generation, gestureID: gestureID)
            },
            cancel: { generation, gestureID in
                cancelSwipeScrub(activation: activation, generation: generation, gestureID: gestureID)
            },
            onDetach: { generation, gestureID in
                detachSwipeScrub(activation: activation, generation: generation, gestureID: gestureID)
            }
        )
            .frame(width: 0, height: 0)

        // Takes the remote while the controls are hidden.
        Color.clear
            .contentShape(Rectangle())
            .focusable(!shown && !hasOpenPanel)
            .focused($focus, equals: .surface)
            .onMoveCommand(perform: handleSurfaceMove)
            .onTapGesture(perform: handleSurfaceTap)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(L("Play")))
    }

    var isChromeActive: Bool { chromeActivation != nil }

    func isCurrentChromeActivation(_ activation: UInt64?) -> Bool {
        guard let activation, let current = chromeActivation else { return false }
        return activation == current
    }

    func activateChrome() {
        chromeActivationCounter &+= 1
        chromeActivation = chromeActivationCounter
    }

    func reconcileItemChange() {
        let itemKey = "\(model.request.id):\(model.request.item.id)"
        guard reconciliation.itemKey != itemKey, isChromeActive else { return }
        let hadBaseline = reconciliation.itemKey != nil
        reconciliation.itemKey = itemKey
        guard hadBaseline else { return }
        if model.request.item.isChannel {
            if panel != nil { closePanel() }
            panelReturnFocus = nil
            panel = nil
            stats = false
            flashChannelHUD()
        }
        model.resetSkipConsumption()
        offer = nil
        offerFresh = false
        freshTask?.cancel()
        freshTask = nil
        notice = nil
        noticeDeadline = nil
        noticeTask?.cancel()
        noticeTask = nil
        sponsorBlockOfferFresh = false
        skipAcc = nil
        skipBadgeVisible = false
        skipBadgeHideTask?.cancel()
        skipBadgeHideTask = nil
    }

    func deactivateChrome() {
        chromeActivation = nil
        hideTask?.cancel()
        hideTask = nil
        hideDeadline = nil
        freshTask?.cancel()
        freshTask = nil
        offerFresh = false
        noticeTask?.cancel()
        noticeTask = nil
        notice = nil
        noticeDeadline = nil
        channelHUDTask?.cancel()
        channelHUDTask = nil
        channelHUD = false
        channelHUDDeadline = nil
        resetScrubHoldState()
        heldSelect = false
        activeSelectHoldGestureID = nil
        resetSwipeGestureState()
        skipBadgeHideTask?.cancel()
        skipBadgeHideTask = nil
        skipAcc = nil
        skipBadgeVisible = false
        sponsorBlockOfferFresh = false
        model.invalidateSeek()
        model.cancelScrubAndSwipe(refreshSkip: false)
        model.liftTask?.cancel()
        model.liftTask = nil
    }

    // MARK: Showing and hiding

    /// Shows the controls, focusing `target` where given.
    func reveal(_ target: PlayerFocus?) {
        guard isChromeActive, panel == nil else { return }
        if channelBrowserOpen { closeChannelBrowser() }
        shown = true
        if let target { focus = target }
        wake()
    }

    func hide() {
        guard isChromeActive, !hasOpenPanel else { return }
        hideTask?.cancel()
        hideTask = nil
        hideDeadline = nil
        shown = false
        focus = .surface
    }

    /// Hides the controls a few seconds after the last press, while the video plays.
    func wake() {
        hideTask?.cancel()
        hideTask = nil
        guard let activation = chromeActivation, !hasOpenPanel else {
            hideDeadline = nil
            return
        }
        let deadline = Date().addingTimeInterval(5)
        hideDeadline = deadline
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, activation == chromeActivation, hideDeadline == deadline,
                  !model.paused, panel == nil, model.failure == nil,
                  !model.isScrubbing, !channelBrowserOpen else { return }
            hide()
        }
    }

    func openChannelBrowser() {
        guard isChromeActive, model.request.item.isChannel, panel == nil else { return }
        hideTask?.cancel()
        hideTask = nil
        hideDeadline = nil
        shown = false
        channelHUD = false
        channelHUDDeadline = nil
        channelBrowserOpen = true
    }

    func closeChannelBrowser() {
        guard isChromeActive else { return }
        channelBrowserOpen = false
        focus = .surface
        flashChannelHUD()
    }

    func open(_ which: PlayerPanel) {
        guard isChromeActive, !channelBrowserOpen else { return }
        hideTask?.cancel()
        hideTask = nil
        hideDeadline = nil
        if panel == nil { panelReturnFocus = focus }
        panel = which
        focus = nil
    }

    func closePanel() {
        guard isChromeActive, let from = panel else { return }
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

    func resetScrubHoldState() {
        activeScrubGestureID = nil
        pressHeld = false
        moveHoldEnd?.cancel()
        moveHoldEnd = nil
        lastMove = nil
    }

    func resetSwipeGestureState() {
        activeSwipeGestureID = nil
        swipeSettlementID &+= 1
        swiping = false
        swipeSettled?.cancel()
        swipeSettled = nil
    }

    func beginScrubHold(_ direction: Int, activation: UInt64?, generation: UInt64, gestureID: UInt64) -> Bool {
        guard isCurrentChromeActivation(activation), generation == model.loadGeneration, canScrub else { return false }
        pressHeld = true
        moveHoldEnd?.cancel()
        moveHoldEnd = nil
        lastMove = nil
        model.startScrub(direction, gestureID: gestureID)
        guard model.scrubGeneration == generation, model.scrubGestureID == gestureID else {
            resetScrubHoldState()
            return false
        }
        activeScrubGestureID = gestureID
        reveal(.bar)
        return true
    }

    func endScrubHold(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeScrubGestureID == gestureID else { return }
        let ownsModelGesture = generation == model.loadGeneration && model.scrubGestureID == gestureID
        resetScrubHoldState()
        guard ownsModelGesture else { return }
        model.endScrub(gestureID: gestureID)
        wake()
    }

    func cancelScrubHold(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeScrubGestureID == gestureID else { return }
        let ownsModelGesture = generation == model.loadGeneration && model.scrubGestureID == gestureID
        resetScrubHoldState()
        guard ownsModelGesture else { return }
        model.cancelScrub(gestureID: gestureID)
        wake()
    }

    func detachScrubHold(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeScrubGestureID == gestureID else { return }
        let ownsModelGesture = generation == model.loadGeneration && model.scrubGestureID == gestureID
        resetScrubHoldState()
        guard ownsModelGesture else { return }
        model.cancelScrub(gestureID: gestureID, refreshSkip: false)
    }

    func beginSelectHold(_: Int, activation: UInt64?, generation: UInt64, gestureID: UInt64) -> Bool {
        guard isCurrentChromeActivation(activation), generation == model.loadGeneration,
              !shown, !hasOpenPanel, !model.isLive, !model.paused,
              model.failure == nil, !isRoadmapYouTubeUpNextFocused else { return false }
        model.beginHold(prefs.holdRate, gestureID: gestureID)
        activeSelectHoldGestureID = gestureID
        heldSelect = true
        return true
    }

    func endSelectHold(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeSelectHoldGestureID == gestureID else { return }
        activeSelectHoldGestureID = nil
        guard generation == model.loadGeneration, model.selectHoldGestureID == gestureID else {
            if model.selectHoldGestureID == nil { heldSelect = false }
            return
        }
        guard heldSelect || model.heldRate != nil else { return }
        model.endHold(gestureID: gestureID)
    }

    func cancelSelectHold(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeSelectHoldGestureID == gestureID else { return }
        activeSelectHoldGestureID = nil
        heldSelect = false
        guard generation == model.loadGeneration, model.selectHoldGestureID == gestureID else { return }
        model.endHold(gestureID: gestureID)
    }

    func detachSelectHold(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeSelectHoldGestureID == gestureID else { return }
        activeSelectHoldGestureID = nil
        heldSelect = false
        guard generation == model.loadGeneration, model.selectHoldGestureID == gestureID else { return }
        model.endHold(gestureID: gestureID)
    }

    func beginSwipeScrub(activation: UInt64?, generation: UInt64, gestureID: UInt64) -> Bool {
        guard isCurrentChromeActivation(activation), generation == model.loadGeneration,
              !model.isLive, model.paused, shown, focus == .bar,
              !hasOpenPanel, model.failure == nil, !model.scrubbing else { return false }
        swiping = true
        swipeSettlementID &+= 1
        swipeSettled?.cancel()
        swipeSettled = nil
        model.startSwipe(gestureID: gestureID)
        guard model.swipeGeneration == generation, model.swipeGestureID == gestureID else {
            resetSwipeGestureState()
            return false
        }
        activeSwipeGestureID = gestureID
        return true
    }

    func changeSwipeScrub(_ share: Double, activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeSwipeGestureID == gestureID,
              generation == model.loadGeneration, model.swipeGestureID == gestureID else { return }
        model.swipe(share, gestureID: gestureID)
    }

    func endSwipeScrub(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), let currentActivation = chromeActivation,
              activeSwipeGestureID == gestureID else { return }
        guard generation == model.loadGeneration, model.swipeGestureID == gestureID else {
            resetSwipeGestureState()
            return
        }
        model.endSwipe(gestureID: gestureID)
        activeSwipeGestureID = nil
        swipeSettlementID &+= 1
        let settlementID = swipeSettlementID
        // The focus engine's own moves from the swipe can trail it; those aren't skips.
        swipeSettled = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, currentActivation == chromeActivation,
                  swipeSettlementID == settlementID else { return }
            swiping = false
            swipeSettled = nil
        }
        wake()
    }

    func cancelSwipeScrub(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeSwipeGestureID == gestureID else { return }
        let ownsModelGesture = generation == model.loadGeneration && model.swipeGestureID == gestureID
        resetSwipeGestureState()
        guard ownsModelGesture else { return }
        model.cancelSwipe(gestureID: gestureID)
        wake()
    }

    func detachSwipeScrub(activation: UInt64?, generation: UInt64, gestureID: UInt64) {
        guard isCurrentChromeActivation(activation), activeSwipeGestureID == gestureID else { return }
        let ownsModelGesture = generation == model.loadGeneration && model.swipeGestureID == gestureID
        resetSwipeGestureState()
        guard ownsModelGesture else { return }
        model.cancelSwipe(gestureID: gestureID, refreshSkip: false)
    }

    func handleSurfaceMove(_ direction: MoveCommandDirection) {
        guard isChromeActive else { return }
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
        guard isChromeActive else { return }
        // Surface vidéo : besoin du geste (pas un Button) pour Select / clic Siri Remote.
        if heldSelect { heldSelect = false; return }
        input()
        reveal(.play)
    }

    func handlePlayPauseCommand() {
        guard isChromeActive else { return }
        input()
        model.togglePause()
        wake()
    }

    func handleExitCommand() {
        guard isChromeActive else { return }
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
            if let offer { model.introDBOfferLifecycle.dismissedOfferKey = offerKey(offer) }
            offerFresh = false
            focus = .surface
        }
        else if shown && model.failure == nil { hide() }
        else { close() }
    }

}
