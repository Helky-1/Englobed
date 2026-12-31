import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
// MARK: - Player chrome

struct PlayerChrome: View {
    @Bindable var model: PlayerModel
    let close: () -> Void
    let playNext: (Item) -> Void
    var openYouTubeChannel: (YouTubeDiscoveryCollection) -> Void = { _ in }
    let finding: Item?
    /// Up or down on a channel's video: the next or previous channel.
    var changeChannel: (Int) -> Void = { _ in }
    /// Dernière chaîne de l’historique, même chemin debouncé que Haut/Bas.
    var previousChannel: () -> Void = {}
    /// Sélection depuis le browser in-player (id + catégorie active).
    var selectChannel: (String, String) -> Void = { _, _ in }
    /// Bandeau de zapping. `nil` = masqué. Dessiné sous le browser (zIndex 30) et les panneaux.
    var zapBannerChannelId: String? = nil
    var zapBannerItemNumber: String? = nil
    /// The stats over the video's corner.
    @State var stats = false
    /// Select was held for faster playback, so its letting go isn't a press.
    @State var heldSelect = false
    @State var activeSelectHoldGestureID: UInt64?
    @State var chromeActivation: UInt64?
    @State var chromeActivationCounter: UInt64 = 0
    @State var reconciliation = PlayerChromeReconciliation()

    @Environment(Session.self) var session
    @Environment(Preferences.self) var prefs
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openRootRoute) var openRootRoute
    /// The segment a skip button is offered for.
    @State var offer: MediaSegment?
    /// The first seconds of an offered segment, when its button shows over hidden controls.
    @State var offerFresh = false
    @State var freshTask: Task<Void, Never>?
    @State var sponsorBlockOfferFresh = false
    /// "Skipped intro", after a skip the settings made.
    @State var notice: String?
    @State var noticeTask: Task<Void, Never>?
    @State var noticeDeadline: Date?
    /// Back hid the up next offer; seeking back before it brings it back.
    @State var upNextDismissed = false
    @State var askingStill = false
    @State var countdownLeft: Double = 15
    @State var playingOn = false

    @State var shown = true
    @State var panel: PlayerPanel?
    @State var panelReturnFocus: PlayerFocus?
    @State var hideTask: Task<Void, Never>?
    @State var hideDeadline: Date?
    @State var controlsTop: CGFloat?
    /// Hauteur du chrome (mesurée) — remplace `UIScreen.main` pour le lift sous-titres.
    @State var viewportHeight: CGFloat = 0
    /// HUD canal après zapping (contrôles cachés) — léger, auto-masqué.
    @State var channelHUD = false
    @State var channelHUDTask: Task<Void, Never>?
    @State var channelHUDDeadline: Date?
    /// Browser chaînes in-player (pad gauche) — ↑↓ naviguent la liste, pas le zap.
    @State var channelBrowserOpen = false
    @StateObject var twitchChat = TwitchChatClient()
    @State var showTwitchChat = false

    /// The share of the screen under the top of the controls, with a little room above them.
    var liftShare: Double {
        guard let controlsTop, viewportHeight > 0 else { return 0 }
        return Double(1 - (controlsTop - EnglobedDesign.space8) / viewportHeight)
    }
    @FocusState var focus: PlayerFocus?
    @Namespace var playerScope
    /// A hold the press watcher reported, which only its letting go ends.
    @State var pressHeld = false
    @State var activeScrubGestureID: UInt64?
    /// The last few left or right moves, which come quickly over and over while a direction is held.
    @State var lastMove: (direction: Int, at: Date, count: Int)?
    @State var moveHoldEnd: Task<Void, Never>?
    /// A swipe along the bar in progress, or just finished.
    @State var swiping = false
    @State var activeSwipeGestureID: UInt64?
    @State var swipeSettled: Task<Void, Never>?
    @State var swipeSettlementID: UInt64 = 0
    /// Cumul des sauts ±step pour le badge (logique pure dans `SkipAccumulator`).
    @State var skipAcc: SkipAccumulator?
    @State var skipBadgeVisible = false
    @State var skipBadgeHideTask: Task<Void, Never>?

    var hasOpenPanel: Bool {
        panel != nil || channelBrowserOpen
    }

    var canScrub: Bool {
        chromeActivation != nil && !model.isLive && !hasOpenPanel && model.failure == nil
            && (!shown || focus == .bar || focus == .surface)
    }

    /// A move left or right, which reads as a hold once it repeats quickly, for remotes and
    /// directions that repeat their move while held. Returns whether it went to a scrub.
    func moved(_ direction: Int) -> Bool {
        guard let activation = chromeActivation else { return false }
        if pressHeld || swiping { return true }
        let now = Date()
        var count = 1
        if let last = lastMove, last.direction == direction, now.timeIntervalSince(last.at) < 0.4 {
            count = last.count + 1
        }
        lastMove = (direction, now, count)
        guard model.scrubbing || count >= 3, canScrub else { return false }
        let gestureID = model.nextGestureID()
        model.startScrub(direction, gestureID: gestureID)
        let generation = model.loadGeneration
        guard model.scrubGeneration == generation, model.scrubGestureID == gestureID else { return false }
        activeScrubGestureID = gestureID
        moveHoldEnd?.cancel()
        moveHoldEnd = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, activation == chromeActivation, lastMove?.at == now,
                  activeScrubGestureID == gestureID else { return }
            endScrubHold(activation: activation, generation: generation, gestureID: gestureID)
        }
        return true
    }

    var isTwitchPlayback: Bool { model.request.item.isTwitchStream }

    private var youTubeUpNextRailIDs: [String] {
        model.youTubeUpNextRail.map { (item: MediaItem) -> String in item.id }
    }

    var body: some View {
        chromeStateModifiers
    }

    private var chromeStack: some View {
        ZStack {
            VideoSurface(model: model, freezeImage: model.zapFreezeImage).ignoresSafeArea()

            chromeTwitchLayer
            chromeGestureLayer
            chromeChannelLayer
            chromeStatusLayer
            chromeControlsLayer
            chromePanelLayer
            chromeTrailingLayer
        }
    }

    @ViewBuilder
    private var chromeTwitchLayer: some View {
        // Anti-pub Twitch : observe `adBlock` seulement (pas tout le PlayerModel).
        if isTwitchPlayback {
            TwitchAdBlockOverlay(state: model.adBlock)
        }

        if isTwitchPlayback, showTwitchChat {
            HStack {
                Spacer(minLength: 0)
                TwitchChatOverlay(client: twitchChat)
                    .padding(.trailing, EnglobedDesign.pageHorizontalMargin)
                    .padding(.vertical, EnglobedDesign.pageVerticalMargin)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var chromeChannelLayer: some View {
        if let bannerId = zapBannerChannelId {
            EngineZapBannerSlot(
                channelId: bannerId,
                itemChannelNumber: zapBannerItemNumber,
                engine: model.engine
            )
        }

        if channelBrowserOpen, model.request.item.isChannel {
            PlayerChannelBrowser(
                currentChannelId: model.request.item.id,
                pendingChannelId: finding?.id,
                onSelect: { id, categoryId in selectChannel(id, categoryId) },
                onClose: { closeChannelBrowser() }
            )
            .transition(.move(edge: .leading).combined(with: .opacity))
            .zIndex(30)
        }
    }

    @ViewBuilder
    private var chromeStatusLayer: some View {
        skipBadgeOverlay
        if !hasOpenPanel {
            SponsorBlockOfferLifetime(
                model: model,
                fresh: $sponsorBlockOfferFresh,
                allowed: skipAllowed,
                activation: chromeActivation
            )
        }
        if let rate = model.heldRate {
            Label(L("%@×", rate.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))),
                  systemImage: "forward.fill")
                .font(EnglobedDesign.font(.headline, .semibold))
                .padding(.horizontal, EnglobedDesign.space24)
                .padding(.vertical, EnglobedDesign.space16)
                .background(EnglobedDesign.opaqueSurface, in: Capsule())
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, EnglobedDesign.pageVerticalMargin)
        }
        if stats {
            StatsOverlay(
                engine: model.engine,
                filename: model.request.source.extra?.filename
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, EnglobedDesign.pageHorizontalMargin)
                .padding(.vertical, EnglobedDesign.pageVerticalMargin)
                .allowsHitTesting(false)
        }

        // Pas de spinner sur le freeze-frame : l’image précédente tient déjà l’écran.
        PlayerWaitingOverlay(
            engine: model.engine,
            waiting: model.waiting && model.failure == nil,
            hasFreezeFrame: model.zapFreezeImage != nil
        )
        if let failure = model.failure, !hasOpenPanel { failureCard(failure) }
    }

    @ViewBuilder
    private var chromeControlsLayer: some View {
        if shown && !hasOpenPanel {
            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomBar
            }
            .transition(.opacity)
        } else if channelHUD, model.request.item.isChannel, model.failure == nil {
            ChannelLiveOverlay(engine: model.engine, channelId: model.request.item.id, item: model.request.item)
                .id(model.request.item.id)
                .padding(.horizontal, EnglobedDesign.pageHorizontalMargin)
                .padding(.top, EnglobedDesign.pageVerticalMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .transition(.opacity)
                .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: model.request.item.id)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var chromePanelLayer: some View {
        if let panel {
            HStack {
                Spacer()
                PlayerPanelView(model: model, panel: panel, play: { episode in
                    closePanel()
                    input()
                    playNext(episode)
                }) { closePanel() }
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var chromeTrailingLayer: some View {
        if !hasOpenPanel && model.failure == nil {
            VStack(alignment: .trailing, spacing: EnglobedDesign.space16) {
                if let notice {
                    Text(notice)
                        .font(EnglobedDesign.font(.body, .medium))
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space16)
                        .background(EnglobedDesign.opaqueSurface, in: Capsule())
                        .transition(.opacity)
                }
                if askingStill {
                    stillWatchingCard
                } else if upNextShown, model.usesYouTubeUpNext, hasYouTubeUpNextContent {
                    youTubeUpNextCard
                } else if upNextShown, !model.usesYouTubeUpNext, let next = model.nextEpisode {
                    upNextCard(next)
                } else if sponsorBlockSkipShown {
                    sponsorBlockSkipButton
                } else if skipShown, let offer {
                    CircleGlassButton(
                        label: skipLabel(offer.type),
                        systemImage: "forward.end.fill",
                        size: 80,
                        glassTransition: .materialize,
                        action: { skip(offer) }
                    )
                    .focused($focus, equals: .skip)
                    .transition(.opacity)
                }
            }
            // Its own focus section, no bigger than what it shows.
            .focusSection()
            .padding(.trailing, EnglobedDesign.pageHorizontalMargin)
            .padding(.bottom, shown ? 300 : EnglobedDesign.pageVerticalMargin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    private var chromeBaseModifiers: some View {
        chromeStack
            .font(EnglobedDesign.font(.body))
            .foregroundStyle(EnglobedDesign.primaryText)
            .focusScope(playerScope)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                guard chromeActivation != nil else { return }
                viewportHeight = height
                if shown { model.liftSubtitles(liftShare) }
            }
            .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: shown)
            .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: panel)
            .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: skipShown)
            .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: channelHUD)
    }

    private var chromeCommandModifiers: some View {
        chromeBaseModifiers
            .onPlayPauseCommand(perform: handlePlayPauseCommand)
            .onExitCommand(perform: handleExitCommand)
            .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: channelBrowserOpen)
            .onAppear {
                activateChrome()
                reconcileItemChange()
                if model.finished {
                    switch handlePlaybackFinished(true) {
                    case .closed, .replacingMedia:
                        return
                    case .stay, .countdown:
                        break
                    }
                } else {
                    enter(model.activeSkipSegment)
                    restoreOfferFreshness()
                }
                showTwitchChat = prefs.flag("twitchChat", false)
                if isTwitchPlayback, showTwitchChat, let login = model.request.item.twitchLogin {
                    twitchChat.connect(channel: login)
                }
                if model.request.item.isChannel {
                    // Contrôles masqués d’emblée → pad gauche ouvre le browser sans Menu préalable.
                    hideTask?.cancel()
                    hideTask = nil
                    hideDeadline = nil
                    shown = false
                    focus = .surface
                    flashChannelHUD()
                    Task { await IPTVStore.shared.prefetchEPG(for: [model.request.item.id], limit: 2) }
                } else {
                    focus = .play
                    wake()
                }
                model.liftSubtitles(shown ? liftShare : 0)
            }
            .onChange(of: model.request.item.id) { _, _ in reconcileItemChange() }
            .onDisappear {
                deactivateChrome()
                twitchChat.disconnect()
            }
            .onChange(of: focus) { _, _ in if shown { wake() } }
            // The subtitles rise over the controls while they show, and settle back as they hide.
            .onChange(of: shown) { _, shown in
                guard isChromeActive else { return }
                model.liftSubtitles(shown ? liftShare : 0)
            }
    }

    private var chromeFinishedModifiers: some View {
        chromeCommandModifiers
            // Fin d’épisode : retour fiche série (pas d’auto-next — spécif. EnglobeD).
            .onChange(of: model.finished) { _, done in
                _ = handlePlaybackFinished(done)
            }
    }

    private var chromeSkipModifiers: some View {
        chromeFinishedModifiers
            // Milestone skip (pas le tick horloge) : entrée / sortie de segment uniquement.
            .onChange(of: model.activeSkipSegment?.id) { _, _ in enter(model.activeSkipSegment) }
            .onChange(of: model.sponsorBlockSkipNoticeID) { _, identifier in
                guard identifier != nil else { return }
                showSponsorBlockSkipNotice()
            }
            .onChange(of: model.request.item.id) { _, _ in reconcileItemChange() }
    }

    private var chromePlaybackModifiers: some View {
        chromeSkipModifiers
            .onChange(of: skipShown) { _, showing in
                guard isChromeActive, !hasOpenPanel else { return }
                if showing && !shown { focus = .skip }
                if !showing && focus == .skip { focus = shown ? .play : .surface }
            }
            .onChange(of: sponsorBlockSkipShown) { _, showing in
                guard isChromeActive, !hasOpenPanel else { return }
                if showing && !shown { focus = .sponsorBlockSkip }
                if !showing && focus == .sponsorBlockSkip { focus = shown ? .play : .surface }
            }
            .onChange(of: youTubeUpNextRailIDs) { _, ids in
                guard isChromeActive, !hasOpenPanel else { return }
                guard let currentFocus = focus, case let .nextItem(id) = currentFocus, !ids.contains(id) else { return }
                focus = ids.first.map { PlayerFocus.nextItem($0) } ?? (shown ? .play : .surface)
            }
    }

    private var chromeStateModifiers: some View {
        chromePlaybackModifiers
            .onChange(of: upNextShown) { _, showing in
                guard isChromeActive else { return }
                if !hasOpenPanel, showing && !shown {
                    if usesRoadmapYouTubeUpNext {
                        if let first = model.youTubeUpNextRail.first {
                            focus = .nextItem(first.id)
                        } else {
                            focus = shown ? .play : .surface
                        }
                    } else {
                        focus = .next
                    }
                }
                if !showing {
                    countdownLeft = prefs.nextCountdown
                    if !hasOpenPanel, isUpNextFocused { focus = shown ? .play : .surface }
                }
            }
            .onChange(of: upNextDue) { _, due in
                guard isChromeActive else { return }
                if !due { upNextDismissed = false }
            }
            .onChange(of: askingStill) { _, asking in
                guard isChromeActive else { return }
                if asking && !hasOpenPanel { focus = .keepWatching }
            }
            .onAppear { countdownLeft = prefs.nextCountdown }
            // Counts down while the offer shows and the video plays, then plays on.
            .task(id: countdownTaskID) {
                guard counting, let activation = chromeActivation else { return }
                while countdownLeft > 0 {
                    try? await Task.sleep(for: .milliseconds(250))
                    if Task.isCancelled || activation != chromeActivation { return }
                    countdownLeft = max(0, countdownLeft - 0.25)
                }
                playOn(auto: true)
            }
            .onChange(of: model.paused) { _, paused in
                guard isChromeActive else { return }
                if paused { if prefs.showOnPauseAndSkip || shown { reveal(nil) } } else { wake() }
            }
    }
}
