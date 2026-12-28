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
    /// Back hid the up next offer; seeking back before it brings it back.
    @State var upNextDismissed = false
    @State var askingStill = false
    @State var countdownLeft: Double = 15
    @State var playingOn = false

    @State var shown = true
    @State var panel: PlayerPanel?
    @State var hideTask: Task<Void, Never>?
    @State var controlsTop: CGFloat?
    /// Hauteur du chrome (mesurée) — remplace `UIScreen.main` pour le lift sous-titres.
    @State var viewportHeight: CGFloat = 0
    /// HUD canal après zapping (contrôles cachés) — léger, auto-masqué.
    @State var channelHUD = false
    @State var channelHUDTask: Task<Void, Never>?
    /// Browser chaînes in-player (pad gauche) — ↑↓ naviguent la liste, pas le zap.
    @State var channelBrowserOpen = false
    @StateObject var twitchChat = TwitchChatClient()
    @State var showTwitchChat = false

    /// The share of the screen under the top of the controls, with a little room above them.
    var liftShare: Double {
        guard let controlsTop, viewportHeight > 0 else { return 0 }
        return Double(1 - (controlsTop - EnglobedTheme.Design.space8) / viewportHeight)
    }
    @FocusState var focus: PlayerFocus?
    @Namespace var playerScope
    /// A hold the press watcher reported, which only its letting go ends.
    @State var pressHeld = false
    /// The last few left or right moves, which come quickly over and over while a direction is held.
    @State var lastMove: (direction: Int, at: Date, count: Int)?
    @State var moveHoldEnd: Task<Void, Never>?
    /// A swipe along the bar in progress, or just finished.
    @State var swiping = false
    @State var swipeSettled: Task<Void, Never>?
    /// Cumul des sauts ±step pour le badge (logique pure dans `SkipAccumulator`).
    @State var skipAcc: SkipAccumulator?
    @State var skipBadgeVisible = false
    @State var skipBadgeHideTask: Task<Void, Never>?

    var canScrub: Bool {
        !model.isLive && panel == nil && model.failure == nil && (!shown || focus == .bar || focus == .surface)
    }

    /// A move left or right, which reads as a hold once it repeats quickly, for remotes and
    /// directions that repeat their move while held. Returns whether it went to a scrub.
    func moved(_ direction: Int) -> Bool {
        if pressHeld || swiping { return true }
        let now = Date()
        var count = 1
        if let last = lastMove, last.direction == direction, now.timeIntervalSince(last.at) < 0.4 {
            count = last.count + 1
        }
        lastMove = (direction, now, count)
        guard model.scrubbing || count >= 3, canScrub else { return false }
        model.startScrub(direction)
        moveHoldEnd?.cancel()
        moveHoldEnd = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, !pressHeld else { return }
            model.endScrub()
            lastMove = nil
            wake()
        }
        return true
    }

    var isTwitchPlayback: Bool { model.request.item.isTwitchStream }

    var body: some View {
        ZStack {
            VideoSurface(model: model, freezeImage: model.zapFreezeImage).ignoresSafeArea()

            // Anti-pub Twitch : observe `adBlock` seulement (pas tout le PlayerModel).
            if isTwitchPlayback {
                TwitchAdBlockOverlay(state: model.adBlock)
            }

            if isTwitchPlayback, showTwitchChat {
                HStack {
                    Spacer(minLength: 0)
                    TwitchChatOverlay(client: twitchChat)
                        .padding(.trailing, EnglobedTheme.Design.pageHorizontalMargin)
                        .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
                }
                .allowsHitTesting(false)
            }

            // Holding left or right scrubs, while the controls are hidden or the bar has focus.
            PressHold(
                begin: { direction in
                    guard canScrub else { return false }
                    pressHeld = true
                    moveHoldEnd?.cancel()
                    model.startScrub(direction)
                    reveal(.bar)
                    return true
                },
                end: {
                    pressHeld = false
                    model.endScrub()
                    wake()
                }
            )
            .frame(width: 0, height: 0)

            // Holding Select on the video plays faster (Held speed) until it's let go.
            PressHold(
                presses: [.select],
                begin: { _ in
                    guard !shown, panel == nil, !model.isLive, !model.paused, model.failure == nil,
                          !isRoadmapYouTubeUpNextFocused else { return false }
                    heldSelect = true
                    model.hold(prefs.holdRate)
                    return true
                },
                end: { model.hold(nil) }
            )
            .frame(width: 0, height: 0)

            // Swiping across the remote while paused, with the bar focused, slides along it.
            SwipeScrub(
                begin: {
                    guard !model.isLive, model.paused, shown, focus == .bar, panel == nil, model.failure == nil,
                          !model.scrubbing else { return false }
                    swiping = true
                    swipeSettled?.cancel()
                    model.startSwipe()
                    return true
                },
                change: { model.swipe($0) },
                end: {
                    model.endSwipe()
                    // The focus engine's own moves from the swipe can trail it; those aren't skips.
                    swipeSettled = Task {
                        try? await Task.sleep(for: .milliseconds(300))
                        if !Task.isCancelled { swiping = false }
                    }
                    wake()
                }
            )
            .frame(width: 0, height: 0)

            // Takes the remote while the controls are hidden.
            Color.clear
                .contentShape(Rectangle())
                .focusable(!shown && panel == nil && !channelBrowserOpen)
                .focused($focus, equals: .surface)
                .onMoveCommand { direction in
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
                .onTapGesture {
                    // Surface vidéo : besoin du geste (pas un Button) pour Select / clic Siri Remote.
                    if heldSelect { heldSelect = false; return }
                    input()
                    reveal(.play)
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(L("Play")))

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

            skipBadgeOverlay
            SponsorBlockOfferLifetime(model: model, fresh: $sponsorBlockOfferFresh, allowed: skipAllowed)
            if let rate = model.heldRate {
                Label(L("%@×", rate.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))),
                      systemImage: "forward.fill")
                    .font(EnglobedTheme.Design.font(.headline, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space16)
                    .background(EnglobedTheme.Design.opaqueSurface, in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, EnglobedTheme.Design.pageVerticalMargin)
            }
            if stats {
                StatsOverlay(engine: model.engine)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                    .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
                    .allowsHitTesting(false)
            }

            // Pas de spinner sur le freeze-frame : l’image précédente tient déjà l’écran.
            PlayerWaitingOverlay(
                engine: model.engine,
                waiting: model.waiting && model.failure == nil,
                hasFreezeFrame: model.zapFreezeImage != nil
            )
            if let failure = model.failure { failureCard(failure) }

            if shown {
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    bottomBar
                }
                .transition(.opacity)
            } else if channelHUD, model.request.item.isChannel, model.failure == nil {
                ChannelLiveOverlay(engine: model.engine, channelId: model.request.item.id, item: model.request.item)
                    .id(model.request.item.id)
                    .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                    .padding(.top, EnglobedTheme.Design.pageVerticalMargin)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .transition(.opacity)
                    .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: model.request.item.id)
                    .allowsHitTesting(false)
            }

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

            if panel == nil && model.failure == nil {
                VStack(alignment: .trailing, spacing: EnglobedTheme.Design.space16) {
                    if let notice {
                        Text(notice)
                            .font(EnglobedTheme.Design.font(.body, .medium))
                            .padding(.horizontal, EnglobedTheme.Design.space24)
                            .padding(.vertical, EnglobedTheme.Design.space16)
                            .background(EnglobedTheme.Design.opaqueSurface, in: Capsule())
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
                            action: { skip(offer) }
                        )
                        .focused($focus, equals: .skip)
                        // Une seule apparition : scale 0.95→1 + fondu (pas de pulsation).
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.95)),
                            removal: .opacity
                        ))
                    }
                }
                // Its own focus section, no bigger than what it shows.
                .focusSection()
                .padding(.trailing, EnglobedTheme.Design.pageHorizontalMargin)
                .padding(.bottom, shown ? 300 : EnglobedTheme.Design.pageVerticalMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .font(EnglobedTheme.Design.font(.body))
        .foregroundStyle(EnglobedTheme.Design.primaryText)
        .focusScope(playerScope)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            viewportHeight = height
            if shown { model.liftSubtitles(liftShare) }
        }
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: shown)
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: panel)
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: skipShown)
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: channelHUD)
        .onPlayPauseCommand { input(); model.togglePause(); wake() }
        .onExitCommand {
            // Menu/Retour du browser : `PlayerChannelBrowser.onExitCommand`
            // (masque le rail d’abord, puis `onClose` → `closeChannelBrowser`).
            if channelBrowserOpen { return }
            else if askingStill { close() }
            else if panel != nil { closePanel() }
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
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: channelBrowserOpen)
        .onAppear {
            showTwitchChat = prefs.flag("twitchChat", false)
            if isTwitchPlayback, showTwitchChat, let login = model.request.item.twitchLogin {
                twitchChat.connect(channel: login)
            }
            if model.request.item.isChannel {
                // Contrôles masqués d’emblée → pad gauche ouvre le browser sans Menu préalable.
                hideTask?.cancel()
                shown = false
                focus = .surface
                flashChannelHUD()
                Task { await IPTVStore.shared.prefetchEPG(for: [model.request.item.id], limit: 2) }
            } else {
                focus = .play
                wake()
            }
        }
        .onChange(of: model.request.item.id) { _, _ in
            guard model.request.item.isChannel else { return }
            // Panneaux liés au flux précédent (pistes / stats) — reset à chaque zap.
            panel = nil
            stats = false
            flashChannelHUD()
        }
        .onDisappear {
            twitchChat.disconnect()
        }
        .onChange(of: focus) { _, _ in if shown { wake() } }
        // The subtitles rise over the controls while they show, and settle back as they hide.
        .onChange(of: shown) { _, shown in model.liftSubtitles(shown ? liftShare : 0) }
        // Fin d’épisode : retour fiche série (pas d’auto-next — spécif. EnglobeD).
        .onChange(of: model.finished) { _, done in
            guard done else { return }
            if model.usesYouTubeUpNext, !model.isLive, !model.request.isTrailer {
                switch YouTubePlaybackPolicy.finishAction(
                    autoplayEnabled: autoplayNext,
                    hasNext: hasAutomaticNextItem,
                    countdownRunning: counting,
                    cancelled: upNextDismissed
                ) {
                case .playNext:
                    playOn(auto: true)
                case .waitForCountdown, .stay:
                    break
                case .close:
                    returnToSeriesDetail()
                    close()
                }
                return
            }
            if autoplayNext, model.nextEpisode != nil {
                playOn(auto: true)
                return
            }
            returnToSeriesDetail()
            close()
        }
        // Milestone skip (pas le tick horloge) : entrée / sortie de segment uniquement.
        .onChange(of: model.activeSkipSegment?.id) { _, _ in enter(model.activeSkipSegment) }
        .onChange(of: model.sponsorBlockSkipNoticeID) { _, identifier in
            guard identifier != nil else { return }
            showSponsorBlockSkipNotice()
        }
        .onChange(of: model.request.item.id) { _, _ in
            model.resetSkipConsumption()
            offer = nil
            offerFresh = false
            freshTask?.cancel()
        }
        .onChange(of: skipShown) { _, showing in
            if showing && !shown { focus = .skip }
            if !showing && focus == .skip { focus = shown ? .play : .surface }
        }
        .onChange(of: sponsorBlockSkipShown) { _, showing in
            if showing && !shown { focus = .sponsorBlockSkip }
            if !showing && focus == .sponsorBlockSkip { focus = shown ? .play : .surface }
        }
        .onChange(of: model.youTubeUpNextRail.map(\.id)) { _, ids in
            guard let focus, case let .nextItem(id) = focus, !ids.contains(id) else { return }
            focus = ids.first.map { PlayerFocus.nextItem($0) } ?? (shown ? .play : .surface)
        }
        .onChange(of: upNextShown) { _, showing in
            if showing && !shown {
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
                if isUpNextFocused { focus = shown ? .play : .surface }
            }
        }
        .onChange(of: upNextDue) { _, due in if !due { upNextDismissed = false } }
        .onChange(of: askingStill) { _, asking in if asking { focus = .keepWatching } }
        .onAppear { countdownLeft = prefs.nextCountdown }
        // Counts down while the offer shows and the video plays, then plays on.
        .task(id: counting) {
            guard counting else { return }
            while countdownLeft > 0 {
                try? await Task.sleep(for: .milliseconds(250))
                if Task.isCancelled { return }
                countdownLeft = max(0, countdownLeft - 0.25)
            }
            playOn(auto: true)
        }
        .onChange(of: model.paused) { _, paused in
            if paused { if prefs.showOnPauseAndSkip || shown { reveal(nil) } } else { wake() }
        }
    }
}
