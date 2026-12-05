import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

// The web app's player as a TV shows it: the title over the top, a purple progress bar with
// chapter marks, and a row of controls, which hide while the video plays. Hidden, the remote
// drives playback itself; shown, its buttons and the bar take focus.

struct PlayerScreen: View {
    let request: PlayRequest
    /// A player opened again from Picture in Picture, which carries on as it was.
    var existing: PlayerModel?
    let close: () -> Void
    /// Lists an episode's versions, for one whose next episode has none that carries on.
    var listVersions: (Item) -> Void = { _ in }

    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: PlayerModel?
    /// Échec de démarrage du moteur / flux (avant création du modèle).
    @State private var startupFailure: String?
    /// Ancre zapping si le modèle a été libéré après une erreur de flux live.
    @State private var zapAnchorId: String?
    /// The episode a version is being found for, to play on in.
    @State private var finding: Item?
    /// Debounce zapping : seule la dernière sélection ouvre un flux.
    @State private var zapGeneration: UInt64 = 0
    @State private var zapDebounceTask: Task<Void, Never>?
    @State private var pendingZapItem: Item?
    /// URL résolue pendant le debounce (sans créneau) — prête au commit.
    @State private var pendingZapRequest: PlayRequest?
    @State private var zapPrefetchTask: Task<Void, Never>?
    /// Bandeau visible dès l’appui, y compris pendant le debounce et le trou sans `PlayerModel`.
    @State private var zapBannerChannelId: String?
    @State private var zapBannerItemNumber: String?
    @State private var zapBannerShown = false
    /// Incrémenté à chaque appui pour annuler le masquage en cours.
    @State private var zapBannerPress: UInt64 = 0

    var body: some View {
        Group {
            if let model {
                PlayerChrome(
                    model: model,
                    close: finish,
                    playNext: { next in Task { await playOn(next) } },
                    finding: finding,
                    changeChannel: { step in Task { await changeChannel(step) } },
                    previousChannel: { zapPreviousChannel() },
                    selectChannel: { id, categoryId in Task { await selectChannel(id, categoryId: categoryId) } },
                    zapBannerChannelId: zapBannerShown ? zapBannerChannelId : nil,
                    zapBannerItemNumber: zapBannerItemNumber
                )
                    // VOD : nouvel id remonte le chrome. IPTV : id stable pour garder le browser ouvert au zap.
                    .id(model.request.item.isChannel ? "iptv-live-player" : model.request.id.uuidString)
            } else if let startupFailure {
                let liveZap = zapAnchorId != nil
                ZStack {
                    Color.black
                    VStack(spacing: Theme.px(16)) {
                        Text(liveZap ? L("This channel didn't play") : L("This version didn't play"))
                            .font(Theme.font(Theme.xl, .semibold))
                        Text(startupFailure)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray300)
                            .multilineTextAlignment(.center)
                        HStack(spacing: Theme.px(12)) {
                            Button(L("Try again")) {
                                Task { await start(request) }
                            }
                            .buttonStyle(SoftPillStyle())
                            Button(L("Back")) { finish() }
                                .buttonStyle(SoftPillStyle())
                        }
                        .focusSection()
                    }
                    .padding(Theme.px(32))
                    .frame(maxWidth: Theme.px(560))
                    .background(RoundedRectangle(cornerRadius: Theme.px(16)).fill(Color(white: 17 / 255).opacity(0.95)))
                }
                .foregroundStyle(.white)
                .onExitCommand { finish() }
                .onMoveCommand { direction in
                    guard liveZap else { return }
                    switch direction {
                    case .up: Task { await changeChannel(-1) }
                    case .down: Task { await changeChannel(1) }
                    default: break
                    }
                }
            } else {
                // Pas d’écran noir sans issue : attente courte puis le timeout du modèle prend le relais.
                Color.black
                    .overlay { ProgressView().scaleEffect(1.4) }
                    .focusable()
            }
        }
        .ignoresSafeArea()
        .overlay {
            ZStack(alignment: .bottom) {
                if let finding, !finding.isChannel {
                    HStack(spacing: Theme.px(12)) {
                        ProgressView()
                        Text(
                            finding.isChannel || IPTVStore.shared.isChangingChannel
                                ? L("Changing channel…")
                                : L("Finding a version of %@…", "\(finding.displayTitle)")
                        )
                        .font(Theme.font(Theme.base, .medium))
                    }
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(Capsule().fill(Color(white: 17 / 255).opacity(0.95)))
                    .padding(.bottom, Theme.px(40))
                }
                // Le chrome est démonté pendant le commit : le bandeau reste sur cet overlay.
                if model == nil, zapBannerShown, let bannerId = zapBannerChannelId {
                    ZapBannerSlot(channelId: bannerId, itemChannelNumber: zapBannerItemNumber)
                }
            }
        }
        .background {
            if zapBannerShown, let model, let bannerId = zapBannerChannelId {
                ZapBannerLifetime(
                    model: model,
                    channelId: bannerId,
                    press: zapBannerPress,
                    startupFailed: startupFailure != nil,
                    onHide: { animated in dismissZapBanner(animated: animated) }
                )
            }
        }
        .onChange(of: startupFailure) { _, failure in
            if failure != nil {
                ZapPhaseModel.shared.set(.idle)
                dismissZapBanner(animated: false)
            }
        }
        .task {
            guard model == nil else { return }
            if let existing {
                model = existing
                TVPictureInPicture.shared.restored()
            } else {
                await start(request)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            let live = model?.request.item.isChannel == true || zapAnchorId != nil || request.item.isChannel
            guard live else { return }
            zapDebounceTask?.cancel()
            zapPrefetchTask?.cancel()
            pendingZapItem = nil
            pendingZapRequest = nil
            finding = nil
            dismissZapBanner(animated: false)
            // Libère le créneau même si le modèle n’a jamais démarré (échec engine).
            finish()
        }
        .onDisappear {
            zapDebounceTask?.cancel()
            zapPrefetchTask?.cancel()
            if let model, model.request.item.isChannel {
                model.stop()
            } else if request.item.isChannel || zapAnchorId != nil {
                // makePlayRequest a pris le créneau avant start() ; sans modèle, stop() ne court pas.
                IPTVStore.shared.endPlayback()
            }
        }
    }

    private func start(_ request: PlayRequest) async {
        // A title in Picture in Picture gives way to this one.
        TVPictureInPicture.shared.stop()
        startupFailure = nil
        model?.stop()
        model = nil
        let engine: AetherEngine
        do {
            engine = try SharedEngine.resolve()
        } catch {
            AppLog.warn("player", "engine start failed: \(error)")
            startupFailure = L("The player couldn't start.")
            if request.item.isChannel { dismissZapBanner(animated: false) }
            return
        }
        if Task.isCancelled { return }
        let plan = LiveStartupPlan.make(
            isChannel: request.item.isChannel,
            isTrailer: request.isTrailer,
            hasStremioAuth: session.authKey != nil,
            animeUpscaling: prefs.animeUpscaling
        )
        if plan.loadShowPicks {
            await ShowPicks.shared.load()
        }
        let base = prefs.trackRules(audioLanguages: request.audioLanguages)
        let tracks = request.isTrailer || request.item.isChannel
            ? base
            : ShowPicks.shared.rules(base, for: request.item, rememberAudio: prefs.rememberAudio, rememberSubtitles: prefs.rememberSubtitles)
        let player = PlayerModel(
            request: request,
            engine: engine,
            tracks: tracks,
            baseTracks: base,
            remember: (prefs.rememberAudio, prefs.rememberSubtitles),
            audioShaping: prefs.audioShaping,
            audioDelay: Double(prefs.audioDelayMs) / 1000,
            liveDisplay: (prefs.liveMatchFrameRate, prefs.liveMatchDynamicRange),
            look: prefs.subtitleLook,
            speakers: prefs.speakers,
            animeUpscaling: prefs.animeUpscaling,
            rules: prefs.playerRules,
            nextPrompt: prefs.nextPrompt,
            nextLead: prefs.nextLead,
            startupPlan: plan,
            iptvUserAgent: prefs.text("iptv.userAgent", "")
        )
        player.scrubPreviews = prefs.seekPreviews
        if plan.loadEpisodeIDs {
            let item = request.item
            let library = session.services.library
            let markUnaired = prefs.markUnaired
            // Ids d’épisodes pour écrire `state.watched` (coches fiche série).
            let episodeIDs = await StremioLibraryBridge.episodeIDs(for: item, session: session)
            player.onProgress = { position, duration, immediate in
                Task { @MainActor in
                    let seriesKey = item.isEpisode
                        ? (item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID))
                        : item.stremioID
                    let known = library.item(id: seriesKey)
                    let row = StremioLibraryBridge.item(
                        from: item,
                        positionSeconds: position,
                        durationSeconds: duration,
                        existing: known,
                        episodeIDs: episodeIDs
                    )
                    await library.recordProgress(item: row, debounce: !immediate)
                }
            }
            player.resolveNextEpisode = { [session] in
                await stremioNextEpisode(after: item, session: session, markUnaired: markUnaired)
            }
        }
        model = player
        startupFailure = nil
        zapAnchorId = request.item.isChannel ? request.item.id : nil
        player.start()
        // Sous-titres addons en arrière-plan après le démarrage (timeout 2,5 s / addon).
        if plan.loadStremioSubtitles {
            Task { await loadStremioSubtitles(into: player, for: request.item) }
        }
    }

    private func loadStremioSubtitles(into player: PlayerModel, for item: Item) async {
        let type = item.isEpisode ? "series" : item.stremioType
        let id = item.stremioID
        let subs = await session.services.subtitles.subtitles(
            type: type, id: id, addons: session.services.installed
        )
        player.addStremioSubtitles(subs)
    }

    /// Plays the next episode here, in the version that carries on from this one: the same binge
    /// group, else the only or first one where allowed. Without one, its versions are listed.
    private func playOn(_ next: Item) async {
        guard finding == nil, let current = model else { return }
        await playOnStremio(next, from: current)
    }

    /// Même logique bingeGroup / fallback, avec les streams des addons Stremio.
    private func playOnStremio(_ next: Item, from current: PlayerModel) async {
        finding = next
        defer { finding = nil }
        if session.services.installed.isEmpty {
            await session.refreshAddons()
        }
        let type = next.isEpisode ? "series" : next.stremioType
        let id = next.stremioID
        let options = await session.services.streams.collect(
            type: type, id: id, addons: session.services.installed
        ).filter(\.isPlayableOnTV).sortedForTriage()
        let sources = options.map { $0.asMediaSource() }
        let group = current.request.source.extra?.bingeGroup
        let carried = group.flatMap { group in sources.first { $0.extra?.bingeGroup == group } }
            ?? (sources.count == 1 || prefs.nextFallbackFirst ? sources.first : nil)
        guard let source = carried else {
            listVersions(next)
            finish()
            return
        }
        LastVersions.set(next.id, source)
        current.stop()
        let startMs = next.userData?.played == true ? nil : next.resumeMs
        let rest = Array(current.request.queue.drop { $0.id != next.id }.dropFirst())
        await start(PlayRequest(item: next, source: source, playSessionId: nil, startMs: startMs, queue: rest))
    }

    private func finish() {
        if let model {
            model.stop()
        } else if request.item.isChannel || zapAnchorId != nil {
            // Échec avant PlayerModel : le créneau anti-ban reste ouvert jusqu’ici.
            IPTVStore.shared.endPlayback()
        }
        close()
    }

    /// Suivant / précédent sur la liste de travail bornée (catégorie / récents / fenêtre).
    /// Debounce 400 ms : seules les presses pendant l’attente mettent à jour la cible ;
    /// le flux courant n’est fermé qu’au commit (puis ouverture du suivant).
    private func changeChannel(_ step: Int) async {
        // Pendant un commit en cours (finding posé, pas de pending), ignorer.
        if finding != nil, pendingZapItem == nil { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        guard let fromId else { return }
        if pendingZapItem == nil, let model, !model.request.item.isChannel { return }
        guard let next = IPTVStore.shared.zap(from: fromId, step: step) else { return }
        ZapHistory.note(fromId)
        queueChannelChange(to: next)
    }

    /// Dernière chaîne de `ZapHistory`, même debounce 400 ms que Haut/Bas (un seul créneau).
    private func zapPreviousChannel() {
        if finding != nil, pendingZapItem == nil { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        guard let fromId else { return }
        if pendingZapItem == nil, let model, !model.request.item.isChannel { return }
        guard let previousId = ZapHistory.previousId(excluding: fromId),
              let channel = IPTVStore.shared.channel(id: previousId) else { return }
        let next = channel.asItem(now: IPTVStore.shared.nowAndNext(for: previousId).now)
        ZapHistory.note(fromId)
        queueChannelChange(to: next)
    }

    /// Sélection explicite depuis le browser in-player (le browser se ferme côté chrome).
    private func selectChannel(_ id: String, categoryId: String) async {
        UserDefaults.standard.set(categoryId, forKey: ShellStateRestore.iptvCategoryKey)
        IPTVStore.shared.invalidateZapWorkspace()
        if finding != nil, pendingZapItem == nil { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        if fromId == id { return }
        guard let channel = IPTVStore.shared.channel(id: id) else { return }
        let pair = IPTVStore.shared.nowAndNext(for: id)
        let next = channel.asItem(now: pair.now)
        if let fromId { ZapHistory.note(fromId) }
        queueChannelChange(to: next)
    }

    private func queueChannelChange(to next: Item) {
        pendingZapItem = next
        pendingZapRequest = nil
        zapAnchorId = next.id
        finding = next
        startupFailure = nil
        presentZapBanner(for: next)
        IPTVStore.shared.markZapStart()
        IPTVStore.shared.logZap("press")
        zapGeneration &+= 1
        let token = zapGeneration
        zapDebounceTask?.cancel()
        zapPrefetchTask?.cancel()
        // Prefetch URL sans créneau pendant le debounce (barrière intacte sur le flux courant).
        zapPrefetchTask = Task {
            let resolved = await IPTVStore.shared.resolvePlayRequest(for: next)
            guard !Task.isCancelled else { return }
            guard IPTVZapDebounce.shouldOpen(generation: token, latest: zapGeneration) else { return }
            if let resolved, resolved.item.id == next.id {
                pendingZapRequest = resolved
            }
        }
        zapDebounceTask = Task {
            let delayMs = UInt64(IPTVZapDebounce.delay * 1000)
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled else { return }
            guard IPTVZapDebounce.shouldOpen(generation: token, latest: zapGeneration) else { return }
            // Laisse une chance au prefetch encore en cours (souvent déjà fini).
            if pendingZapRequest == nil, let prefetch = zapPrefetchTask {
                await prefetch.value
            }
            let target = pendingZapItem
            let prefetched = pendingZapRequest
            pendingZapItem = nil
            pendingZapRequest = nil
            await commitChannelChange(to: target, prefetched: prefetched)
        }
    }

    /// Ferme le flux courant **avant** d’ouvrir le suivant (grâce barrière + un seul flux).
    private func commitChannelChange(to next: Item?, prefetched: PlayRequest? = nil) async {
        guard let next else {
            finding = nil
            dismissZapBanner(animated: false)
            return
        }
        finding = next
        defer { finding = nil }
        startupFailure = nil
        // EPG ponctuel pour l’overlay (now/next) — sous-ensemble voisin, pas le guide mondial.
        Task {
            await IPTVStore.shared.prefetchEPG(for: [next.id], limit: 2)
        }
        let reuse = prefetched?.item.id == next.id ? prefetched : nil
        // Zap doux : même PlayerModel / VideoSurface / bag ; HDMI non remis à nil.
        if let live = model, live.canSwitchLiveChannel {
            live.prepareLiveChannelSwitch()
            guard let request = await IPTVStore.shared.makePlayRequest(for: next, prefetched: reuse) else {
                dismissZapBanner(animated: false)
                live.markChannelSwitchFailed(
                    IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                )
                return
            }
            live.switchLiveChannel(to: request)
            return
        }
        // Repli : première lecture / modèle hors service → stop + nouveau modèle.
        model?.stop()
        model = nil
        guard let request = await IPTVStore.shared.makePlayRequest(for: next, prefetched: reuse) else {
            dismissZapBanner(animated: false)
            startupFailure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
            return
        }
        await start(request)
    }

    /// Visible tout de suite (pas d’animation d’entrée) : le contenu est là avant 100 ms.
    private func presentZapBanner(for item: Item) {
        guard item.isChannel else { return }
        zapBannerPress &+= 1
        zapBannerChannelId = item.id
        zapBannerItemNumber = item.channelNumber
        ZapPhaseModel.shared.set(.idle)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            zapBannerShown = true
        }
    }

    private func dismissZapBanner(animated: Bool) {
        guard zapBannerShown else { return }
        if animated {
            withAnimation(Motion.ease(Motion.base)) {
                zapBannerShown = false
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                zapBannerShown = false
            }
        }
    }
}

/// Episodes played on by themselves since anyone last pressed anything, for "Are you still watching?".
@MainActor
enum UnattendedPlays {
    static var count = 0
}

/// Apparition immédiate, sortie en fondu (et léger déplacement sauf Reduce Motion).
private struct ZapBannerSlot: View {
    let channelId: String
    var itemChannelNumber: String?
    var liveWidth: Int = 0
    var liveHeight: Int = 0
    var liveCodec: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZapBanner(
            channelId: channelId,
            itemChannelNumber: itemChannelNumber,
            liveWidth: liveWidth,
            liveHeight: liveHeight,
            liveCodec: liveCodec
        )
            .id(channelId)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .allowsHitTesting(false)
            .focusable(false)
    }
}

/// Relie le bandeau aux `@Published` du moteur (résolution / codec du flux).
private struct EngineZapBannerSlot: View {
    let channelId: String
    var itemChannelNumber: String?
    @ObservedObject var engine: AetherEngine

    var body: some View {
        ZapBannerSlot(
            channelId: channelId,
            itemChannelNumber: itemChannelNumber,
            liveWidth: Int(engine.sourceVideoWidth),
            liveHeight: Int(engine.sourceVideoHeight),
            liveCodec: engine.sourceVideoCodecName
        )
    }
}

/// Masque le bandeau 5 s après le retour à `idle` une fois la chaîne visée réellement en lecture.
private struct ZapBannerLifetime: View {
    @ObservedObject var model: PlayerModel
    @ObservedObject private var phases = ZapPhaseModel.shared
    let channelId: String
    let press: UInt64
    let startupFailed: Bool
    let onHide: (Bool) -> Void

    @State private var task: Task<Void, Never>?

    private var playbackStarted: Bool {
        model.started && model.failure == nil && model.request.item.id == channelId
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { evaluate() }
            .onDisappear { task?.cancel() }
            .onChange(of: phases.phase) { _, _ in evaluate() }
            .onChange(of: model.started) { _, _ in evaluate() }
            .onChange(of: model.failure) { _, _ in evaluate() }
            .onChange(of: channelId) { _, _ in task?.cancel() }
            .onChange(of: press) { _, _ in task?.cancel() }
            .onChange(of: startupFailed) { _, _ in evaluate() }
    }

    private func evaluate() {
        task?.cancel()
        task = nil
        if startupFailed || (model.failure != nil && model.request.item.id == channelId) {
            onHide(false)
            return
        }
        guard playbackStarted, phases.phase == .idle else { return }
        task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            onHide(true)
        }
    }
}

private enum PlayerFocus: Hashable {
    case surface, bar, play, previous, back, forward, tracks, audio, chapters, skip, next, keepWatching, stop, sync, episodes, stats, quality
}

private enum PlayerPanel: Hashable {
    case tracks, audio, chapters, sync, episodes, quality
}

private struct PlayerChrome: View {
    @ObservedObject var model: PlayerModel
    let close: () -> Void
    let playNext: (Item) -> Void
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
    @State private var stats = false
    /// Select was held for faster playback, so its letting go isn't a press.
    @State private var heldSelect = false

    @EnvironmentObject private var session: Session
    @EnvironmentObject private var prefs: Preferences
    @Environment(\.openRootRoute) private var openRootRoute
    /// The segment a skip button is offered for.
    @State private var offer: MediaSegment?
    /// The first seconds of an offered segment, when its button shows over hidden controls.
    @State private var offerFresh = false
    @State private var freshTask: Task<Void, Never>?
    /// "Skipped intro", after a skip the settings made.
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    /// Back hid the up next offer; seeking back before it brings it back.
    @State private var upNextDismissed = false
    @State private var askingStill = false
    @State private var countdownLeft: Double = 15
    @State private var playingOn = false

    @State private var shown = true
    @State private var panel: PlayerPanel?
    @State private var hideTask: Task<Void, Never>?
    @State private var controlsTop: CGFloat?
    /// HUD canal après zapping (contrôles cachés) — léger, auto-masqué.
    @State private var channelHUD = false
    @State private var channelHUDTask: Task<Void, Never>?
    /// Browser chaînes in-player (pad gauche) — ↑↓ naviguent la liste, pas le zap.
    @State private var channelBrowserOpen = false
    @StateObject private var twitchChat = TwitchChatClient()
    @State private var showTwitchChat = false

    /// The share of the screen under the top of the controls, with a little room above them.
    private var liftShare: Double {
        guard let controlsTop else { return 0 }
        let height = UIScreen.main.bounds.height
        return height > 0 ? Double(1 - (controlsTop - Theme.px(8)) / height) : 0
    }
    @FocusState private var focus: PlayerFocus?
    /// A hold the press watcher reported, which only its letting go ends.
    @State private var pressHeld = false
    /// The last few left or right moves, which come quickly over and over while a direction is held.
    @State private var lastMove: (direction: Int, at: Date, count: Int)?
    @State private var moveHoldEnd: Task<Void, Never>?
    /// A swipe along the bar in progress, or just finished.
    @State private var swiping = false
    @State private var swipeSettled: Task<Void, Never>?

    private var canScrub: Bool {
        !model.isLive && panel == nil && model.failure == nil && (!shown || focus == .bar || focus == .surface)
    }

    /// A move left or right, which reads as a hold once it repeats quickly, for remotes and
    /// directions that repeat their move while held. Returns whether it went to a scrub.
    private func moved(_ direction: Int) -> Bool {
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

    private var isTwitchPlayback: Bool { model.request.item.isTwitchStream }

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
                        .padding(.trailing, Theme.px(24))
                        .padding(.vertical, Theme.px(48))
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
                    guard !shown, panel == nil, !model.isLive, !model.paused, model.failure == nil else { return false }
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
                    case .left where model.isLive, .right where model.isLive: reveal(.play)
                    case .left: if !moved(-1) { model.skip(-step) }; if prefs.showOnPauseAndSkip { reveal(.bar) }
                    case .right: if !moved(1) { model.skip(step) }; if prefs.showOnPauseAndSkip { reveal(.bar) }
                    // Zap ↑↓ seulement si le browser est fermé (sinon focus dans la liste).
                    case .up where model.request.item.isChannel && !channelBrowserOpen: changeChannel(-1)
                    case .down where model.request.item.isChannel && !channelBrowserOpen: changeChannel(1)
                    default: reveal(.play)
                    }
                }
                .onTapGesture {
                    if heldSelect { heldSelect = false; return }
                    input()
                    reveal(.play)
                }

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

            if let rate = model.heldRate {
                Label(L("%@×", rate.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))),
                      systemImage: "forward.fill")
                    .font(Theme.font(Theme.lg, .semibold))
                    .padding(.horizontal, Theme.px(18))
                    .padding(.vertical, Theme.px(10))
                    .background(Capsule().fill(.black.opacity(0.6)))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, Theme.px(48))
            }
            if stats {
                StatsOverlay(engine: model.engine)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(Theme.px(48))
                    .allowsHitTesting(false)
            }

            // Pas de spinner sur le freeze-frame : l’image précédente tient déjà l’écran.
            if model.waiting && model.failure == nil && model.zapFreezeImage == nil {
                ProgressView().scaleEffect(1.6)
            }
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
                    .padding(.horizontal, Theme.px(32))
                    .padding(.top, Theme.px(36))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .transition(.opacity)
                    .animation(Motion.ease(Motion.base), value: model.request.item.id)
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
                VStack(alignment: .trailing, spacing: Theme.px(12)) {
                    if let notice {
                        Text(notice)
                            .font(Theme.font(Theme.sm, .medium))
                            .padding(.horizontal, Theme.px(14))
                            .padding(.vertical, Theme.px(8))
                            .background(Capsule().fill(.black.opacity(0.7)))
                            .transition(.opacity)
                    }
                    if askingStill {
                        stillWatchingCard
                    } else if upNextShown, let next = model.nextEpisode {
                        upNextCard(next)
                    } else if skipShown, let offer {
                        Button { skip(offer) } label: {
                            Label(skipLabel(offer.type), systemImage: "forward.end.fill")
                        }
                        .buttonStyle(SkipStyle())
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
                .padding(.trailing, Theme.px(40))
                .padding(.bottom, shown ? Theme.px(150) : Theme.px(48))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .font(Theme.font(Theme.base))
        .foregroundStyle(.white)
        .animation(Motion.ease(Motion.base), value: shown)
        .animation(Motion.ease(Motion.base), value: panel)
        .animation(Motion.ease(Motion.base), value: skipShown)
        .animation(Motion.ease(Motion.base), value: channelHUD)
        .onPlayPauseCommand { input(); model.togglePause(); wake() }
        .onExitCommand {
            if channelBrowserOpen { closeChannelBrowser() }
            else if askingStill { close() }
            else if panel != nil { closePanel() }
            else if upNextShown && (focus == .next || !shown) {
                upNextDismissed = true
                focus = shown ? .play : .surface
            } else if skipShown && focus == .skip && !shown {
                offerFresh = false
                focus = .surface
            }
            else if shown && model.failure == nil { hide() }
            else { close() }
        }
        .animation(Motion.ease(Motion.base), value: channelBrowserOpen)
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
            if prefs.autoplayNext, model.nextEpisode != nil {
                playOn(auto: true)
                return
            }
            returnToSeriesDetail()
            close()
        }
        // Milestone skip (pas le tick horloge) : entrée / sortie de segment uniquement.
        .onChange(of: model.activeSkipSegment?.id) { _, _ in enter(model.activeSkipSegment) }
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
        .onChange(of: upNextShown) { _, showing in
            if showing && !shown { focus = .next }
            if !showing {
                countdownLeft = prefs.nextCountdown
                if focus == .next { focus = shown ? .play : .surface }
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

    // MARK: Top

    private var topBar: some View {
        HStack(spacing: Theme.px(16)) {
            Image(systemName: "arrow.left").font(.system(size: Theme.px(20), weight: .medium))
            if model.request.item.isChannel {
                ChannelLiveOverlay(engine: model.engine, channelId: model.request.item.id, item: model.request.item)
            } else {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(model.request.item.isEpisode ? (model.request.item.seriesName ?? "") : (model.request.item.name ?? ""))
                        .font(Theme.font(17, .semibold))
                        .lineLimit(1)
                    if model.request.item.isEpisode {
                        Text(model.request.item.displayTitle)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                    }
                    if let filename = model.request.source.extra?.filename, !filename.isEmpty {
                        Text(filename)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                    // The pause screen: what it's about, while it waits.
                    if model.paused && !model.isLive, let overview = model.overview, !overview.isEmpty {
                        Text(overview)
                            .font(Theme.font(Theme.base))
                            .foregroundStyle(Theme.gray200)
                            .lineLimit(4)
                            .frame(maxWidth: Theme.px(720), alignment: .leading)
                            .padding(.top, Theme.px(10))
                            .transition(.opacity)
                    }
                }
            }
            Spacer()
            if prefs.showClock {
                // The time of day, as the web app's player shows it.
                TimelineView(.everyMinute) { context in
                    Text(prefs.time(context.date))
                        .font(Theme.font(17, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.gray200)
                }
            }
        }
        .padding(.horizontal, Theme.px(32))
        .padding(.top, Theme.px(28))
        .padding(.bottom, Theme.px(48))
        .background(
            LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom)
        )
    }

    private func flashChannelHUD() {
        channelHUD = true
        channelHUDTask?.cancel()
        channelHUDTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            channelHUD = false
        }
    }

    // MARK: Bottom

    /// Direct IPTV (jamais Twitch) : barre programme à la place du trait live.
    private var iptvLiveChrome: Bool {
        model.isLive && model.request.item.isChannel && !model.request.item.isTwitchStream
    }

    private var previousChannelID: String? {
        guard iptvLiveChrome else { return nil }
        guard let id = ZapHistory.previousId(excluding: model.request.item.id) else { return nil }
        return IPTVStore.shared.channel(id: id) == nil ? nil : id
    }

    private var bottomBar: some View {
        VStack(spacing: Theme.px(14)) {
            if iptvLiveChrome {
                LivePlaybackBar(
                    channelId: model.request.item.id,
                    itemChannelNumber: model.request.item.channelNumber
                )
            } else if model.isLive {
                // A live source has no timeline to move along.
                Capsule().fill(Theme.brand500).frame(height: Theme.px(4))
            } else {
            ProgressTrack(
                clock: model.clock,
                scrub: model.scrubState,
                chapters: model.chapters,
                focused: focus == .bar
            )
                .focusable(shown && panel == nil)
                .focused($focus, equals: .bar)
                .onMoveCommand { direction in
                    input()
                    switch direction {
                    case .left: if !moved(-1) { model.skip(-step) }
                    case .right: if !moved(1) { model.skip(step) }
                    case .down: if !swiping { focus = .play }
                    default: break
                    }
                    wake()
                }
                .onTapGesture { model.togglePause(); wake() }
                // Floats over the bar, so the controls stay where they are while it shows.
                .overlay(alignment: .bottomLeading) {
                    ScrubPreviewOverlay(clock: model.clock, scrub: model.scrubState)
                }
            }
            HStack(spacing: Theme.px(8)) {
                Button { model.togglePause() } label: {
                    Image(systemName: model.paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(BigPlayStyle(caption: iptvLiveChrome ? (model.paused ? L("Lecture") : L("Pause")) : nil))
                .focused($focus, equals: .play)
                .accessibilityLabel(Text(model.paused ? L("Lecture") : L("Pause")))
                if previousChannelID != nil {
                    Button { previousChannel() } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(ControlIconStyle(caption: L("Chaîne précédente")))
                    .focused($focus, equals: .previous)
                    .frame(minWidth: 66, minHeight: 66)
                    .accessibilityLabel(Text(L("Chaîne précédente")))
                }
                if model.isLive, !iptvLiveChrome {
                    Text(L("LIVE"))
                        .font(Theme.font(Theme.sm, .bold))
                        .padding(.horizontal, Theme.px(10))
                        .padding(.vertical, Theme.px(4))
                        .background(Capsule().fill(Color.red.opacity(0.85)))
                        .padding(.leading, Theme.px(12))
                        .accessibilityLabel(Text(L("EN DIRECT")))
                    if isTwitchPlayback {
                        if model.twitchQualities.count > 1 {
                            Button { open(.quality) } label: {
                                Text(model.twitchQualityShortLabel)
                            }
                            .buttonStyle(SoftPillStyle())
                            .focused($focus, equals: .quality)
                            .padding(.leading, Theme.px(8))
                            .accessibilityLabel(Text(L("Quality")))
                        }
                        Button {
                            showTwitchChat.toggle()
                            prefs.set("twitchChat", showTwitchChat ? "1" : "0", fallback: "0")
                            if showTwitchChat, let login = model.request.item.twitchLogin {
                                twitchChat.connect(channel: login)
                            } else {
                                twitchChat.disconnect()
                            }
                        } label: {
                            Image(systemName: showTwitchChat ? "bubble.left.and.bubble.right.fill" : "bubble.left.and.bubble.right")
                        }
                        .buttonStyle(ControlIconStyle(caption: L("Chat")))
                        .padding(.leading, Theme.px(8))
                        .accessibilityLabel(Text(L("Chat")))
                    }
                } else if !model.isLive {
                    Button { model.skip(-step) } label: { Image(systemName: "gobackward.\(prefs.seekStep)") }
                        .buttonStyle(ControlIconStyle(caption: L("Back")))
                        .focused($focus, equals: .back)
                    Button { model.skip(step) } label: { Image(systemName: "goforward.\(prefs.seekStep)") }
                        .buttonStyle(ControlIconStyle(caption: L("Forward")))
                        .focused($focus, equals: .forward)
                    PlaybackTimeLabel(
                        clock: model.clock,
                        scrub: model.scrubState,
                        showTimeLeft: prefs.showTimeLeft
                    )
                    .padding(.leading, Theme.px(12))
                }
                Spacer()
                if model.request.item.isEpisode {
                    Button { open(.episodes) } label: { Image(systemName: "list.and.film") }
                        .buttonStyle(ControlIconStyle(caption: L("Episodes")))
                        .focused($focus, equals: .episodes)
                }
                // Audio and subtitles each have their own button, so a long subtitle list doesn't
                // bury the audio tracks.
                Button { open(.audio) } label: { Image(systemName: "speaker.wave.2") }
                    .buttonStyle(ControlIconStyle(caption: L("Audio")))
                    .focused($focus, equals: .audio)
                Button { open(.tracks) } label: { Image(systemName: "captions.bubble") }
                    .buttonStyle(ControlIconStyle(caption: L("Subtitles")))
                    .focused($focus, equals: .tracks)
                if !model.isLive {
                    Button { open(.sync) } label: { Image(systemName: "timer") }
                        .buttonStyle(ControlIconStyle(caption: L("Sync")))
                        .focused($focus, equals: .sync)
                }
                if !model.chapters.isEmpty {
                    Button { open(.chapters) } label: { Image(systemName: "list.bullet") }
                        .buttonStyle(ControlIconStyle(caption: L("Chapters")))
                        .focused($focus, equals: .chapters)
                }
                Button { stats.toggle() } label: { Image(systemName: stats ? "chart.bar.fill" : "chart.bar") }
                    .buttonStyle(ControlIconStyle(caption: L("Stats")))
                    .focused($focus, equals: .stats)
            }
            .focusSection()
        }
        // Where the controls start, which the subtitles are kept above while they show.
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { top in
            controlsTop = top
            if shown { model.liftSubtitles(liftShare) }
        }
        .padding(.horizontal, Theme.px(20))
        .padding(.bottom, Theme.px(16))
        .padding(.top, Theme.px(64))
        .background(
            LinearGradient(colors: [.black.opacity(0.9), .black.opacity(0.5), .clear], startPoint: .bottom, endPoint: .top)
        )
    }

    private func failureCard(_ failure: String) -> some View {
        let isChannel = model.request.item.isChannel
        return VStack(spacing: Theme.px(12)) {
            Text(isChannel ? L("This channel didn't play") : L("This version didn't play"))
                .font(Theme.font(Theme.xl, .semibold))
            Text(failure)
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray300)
                .multilineTextAlignment(.center)
            HStack(spacing: Theme.px(12)) {
                Button(L("Try again")) {
                    if isChannel {
                        model.retryLiveLoad()
                    } else {
                        model.retryPlayback()
                    }
                    wake()
                }
                .buttonStyle(SoftPillStyle())
                Button(L("Back")) { close() }
                    .buttonStyle(SoftPillStyle())
            }
            .focusSection()
            if isChannel {
                Text(L("Press Back to leave. You can also change channel with Up or Down."))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
            }
        }
        .padding(Theme.px(32))
        .frame(maxWidth: Theme.px(560))
        .background(RoundedRectangle(cornerRadius: Theme.px(16)).fill(Color(white: 17 / 255).opacity(0.95)))
        .onMoveCommand { direction in
            guard isChannel else { return }
            switch direction {
            case .up: changeChannel(-1)
            case .down: changeChannel(1)
            default: break
            }
        }
    }

    /// The seek step the settings choose, in seconds.
    private var step: Double { Double(prefs.seekStep) }

    // MARK: Skipping and the next episode

    /// Someone's there: the run of episodes played on by themselves starts over.
    private func input() { UnattendedPlays.count = 0 }

    /// Pas de skip pendant pubs/chargement, live IPTV / Twitch.
    private var skipAllowed: Bool {
        !model.isLive
            && !isTwitchPlayback
            && !model.waiting
            && model.started
            && model.failure == nil
            && !model.isScrubbing
    }

    private func introID(_ segment: MediaSegment) -> String {
        IntroDBSegment(type: segment.type, start: segment.start, end: segment.end).id
    }

    /// Credits that end the episode, which the next episode's offer takes over from.
    private func endsEpisode(_ segment: MediaSegment) -> Bool {
        IntroDBSkipLogic.endsEpisode(
            IntroDBSegment(type: segment.type, start: segment.start, end: segment.end),
            duration: model.duration
        )
    }

    /// Offre up-next active (seuil calculé dans `PlayerModel`, pas à chaque tick chrome).
    private var upNextDue: Bool { model.upNextEligible }
    private var upNextShown: Bool { upNextDue && !upNextDismissed && !askingStill && !playingOn && finding == nil }
    private var counting: Bool { upNextShown && prefs.autoplayNext && !model.paused }

    private var skipShown: Bool {
        guard skipAllowed, let offer, model.activeSkipSegment?.id == offer.id else { return false }
        // The next episode's offer stands in for skipping the credits.
        if offer.type == "Outro" && endsEpisode(offer) && upNextDue && !upNextDismissed { return false }
        // Visible tant que offerFresh (max 10 s) ou contrôles affichés.
        return shown || offerFresh
    }

    /// A segment starting: skipped where the settings say, else offered as a button.
    private func enter(_ segment: MediaSegment?) {
        freshTask?.cancel()
        offerFresh = false
        // Segment quitté sans skip → consommé (ne réapparaît pas en avançant).
        if let previous = offer, segment.map(introID) != introID(previous) {
            model.consumeSkipSegment(introID(previous))
        }
        offer = nil
        guard skipAllowed, let segment else { return }
        let sid = introID(segment)
        switch prefs.segmentAction(segment.type) {
        case "skip":
            // Intro never auto-skips (prefs.segmentAction already remaps); keep as safety net.
            if segment.type == "Intro" {
                presentOffer(segment)
                return
            }
            // Credits before the next episode's offer are left to it (pas de double déclenchement).
            if segment.type == "Outro" && endsEpisode(segment),
               model.nextEpisode != nil, prefs.nextPrompt != "off" {
                model.consumeSkipSegment(sid)
                return
            }
            model.consumeSkipSegment(sid)
            let target = IntroDBSkipLogic.seekTarget(end: segment.end, duration: model.duration)
            model.seek(to: target)
            show(skippedLabel(segment.type))
            if (segment.type == "Outro" || segment.type == "Preview"), endsEpisode(segment) {
                // Enchaîne le comportement fin d’épisode existant sans double seek.
                return
            }
        case "ask":
            presentOffer(segment)
        default:
            // "none" : marque consommé pour ne pas réévaluer en boucle.
            model.consumeSkipSegment(sid)
        }
    }

    private func presentOffer(_ segment: MediaSegment) {
        offer = segment
        offerFresh = true
        let sid = introID(segment)
        freshTask = Task {
            try? await Task.sleep(for: .seconds(IntroDBSkipLogic.offerTimeoutSeconds))
            guard !Task.isCancelled else { return }
            offerFresh = false
            // Timeout 10 s sans usage → consommé (ne réapparaît pas).
            if offer.map(introID) == sid {
                model.consumeSkipSegment(sid)
                offer = nil
            }
        }
    }

    private func skip(_ segment: MediaSegment) {
        input()
        offer = nil
        freshTask?.cancel()
        model.consumeSkipSegment(introID(segment))
        let target = IntroDBSkipLogic.seekTarget(end: segment.end, duration: model.duration)
        model.seek(to: target)
        wake()
        if (segment.type == "Outro" || segment.type == "Preview"), endsEpisode(segment) {
            // Laisse onChange(finished) / up-next gérer la suite — pas de second déclenchement ici.
        }
    }

    private func show(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func skipLabel(_ type: String) -> String {
        ["Intro": L("Skip intro"), "Recap": L("Skip recap"), "Outro": L("Skip credits"), "Preview": L("Skip preview"),
         "Commercial": L("Skip ad")][type] ?? L("Skip")
    }

    private func skippedLabel(_ type: String) -> String {
        ["Intro": L("Skipped intro"), "Recap": L("Skipped recap"), "Outro": L("Skipped credits"), "Preview": L("Skipped preview"),
         "Commercial": L("Skipped ad")][type] ?? L("Skipped")
    }

    /// Ferme vers la fiche série après la fin d’un épisode (remplace la pile, pas d’empilement).
    private func returnToSeriesDetail() {
        let item = model.request.item
        guard item.isEpisode else { return }
        let seriesId = item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID)
        guard !seriesId.isEmpty else { return }
        DetailArrival.focusNextEpisode = true
        openRootRoute(.item(Item(id: seriesId, name: item.seriesName, type: "Series")))
    }

    /// Moves on to the next episode; by itself, after a run of them, it asks first.
    private func playOn(auto: Bool) {
        guard !playingOn else { return }
        guard let next = model.nextEpisode else {
            returnToSeriesDetail()
            return close()
        }
        if auto {
            let limit = prefs.stillWatching
            if limit > 0 && UnattendedPlays.count + 1 >= limit {
                askingStill = true
                if !model.paused && !model.finished { model.togglePause() }
                return
            }
            UnattendedPlays.count += 1
        } else {
            input()
        }
        playingOn = true
        playNext(next)
    }

    private func upNextCard(_ next: Item) -> some View {
        HStack(spacing: Theme.px(14)) {
            if let url = ArtURL.still(next, height: 180) {
                RemoteImage(url: url)
                    .frame(width: Theme.px(144), height: Theme.px(81))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                Text(model.request.queue.isEmpty ? L("Next episode") : L("Up next")).font(Theme.font(Theme.xs, .medium)).foregroundStyle(Theme.gray400)
                Text(next.displayTitle).font(Theme.font(Theme.base, .semibold)).lineLimit(1)
                Button { playOn(auto: false) } label: {
                    Label(counting ? L("Playing in %@s", "\(max(1, Int(countdownLeft.rounded(.up))))") : L("Play next"),
                          systemImage: "play.fill")
                        .monospacedDigit()
                }
                .buttonStyle(SoftPillStyle(selected: true))
                .focused($focus, equals: .next)
            }
        }
        .padding(Theme.px(14))
        .frame(maxWidth: Theme.px(440), alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous).fill(Color(white: 17 / 255).opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous).stroke(.white.opacity(0.1), lineWidth: Theme.px(1)))
        .transition(.opacity)
    }

    private var stillWatchingCard: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(L("Are you still watching?")).font(Theme.font(Theme.lg, .semibold))
            HStack(spacing: Theme.px(8)) {
                Button(L("Keep watching")) {
                    askingStill = false
                    playOn(auto: false)
                }
                .buttonStyle(SoftPillStyle(selected: true))
                .focused($focus, equals: .keepWatching)
                Button(L("Stop")) { close() }
                    .buttonStyle(SoftPillStyle())
                    .focused($focus, equals: .stop)
            }
        }
        .padding(Theme.px(18))
        .background(RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous).fill(Color(white: 17 / 255).opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous).stroke(.white.opacity(0.1), lineWidth: Theme.px(1)))
        .transition(.opacity)
    }

    // MARK: Showing and hiding

    /// Shows the controls, focusing `target` where given.
    private func reveal(_ target: PlayerFocus?) {
        if channelBrowserOpen { closeChannelBrowser() }
        shown = true
        if let target { focus = target }
        wake()
    }

    private func hide() {
        hideTask?.cancel()
        shown = false
        focus = .surface
    }

    /// Hides the controls a few seconds after the last press, while the video plays.
    private func wake() {
        hideTask?.cancel()
        guard !channelBrowserOpen else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, !model.paused, panel == nil, model.failure == nil,
                  !model.isScrubbing, !channelBrowserOpen else { return }
            hide()
        }
    }

    private func openChannelBrowser() {
        guard model.request.item.isChannel else { return }
        hideTask?.cancel()
        shown = false
        panel = nil
        channelHUD = false
        channelBrowserOpen = true
    }

    private func closeChannelBrowser() {
        channelBrowserOpen = false
        focus = .surface
        flashChannelHUD()
    }

    private func open(_ which: PlayerPanel) {
        hideTask?.cancel()
        panel = which
    }

    private func closePanel() {
        let from = panel
        panel = nil
        switch from {
        case .tracks: focus = .tracks
        case .audio: focus = .audio
        case .chapters: focus = .chapters
        case .sync: focus = .sync
        case .episodes: focus = .episodes
        case .quality: focus = .quality
        case nil: break
        }
        wake()
    }

}

private func playerClockLabel(_ seconds: Double) -> String {
    let total = Int(seconds.isFinite ? max(seconds, 0) : 0)
    return total >= 3600
        ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
        : String(format: "%d:%02d", total / 60, total % 60)
}

/// Labels temps — abonnés à l’horloge / scrub seulement.
private struct PlaybackTimeLabel: View {
    @ObservedObject var clock: PlayerClock
    @ObservedObject var scrub: PlayerScrubState
    let showTimeLeft: Bool

    var body: some View {
        let at = scrub.target ?? clock.position
        HStack(spacing: 0) {
            Text(playerClockLabel(at))
            Text(showTimeLeft
                 ? " / -" + playerClockLabel(max(clock.duration - at, 0))
                 : " / " + playerClockLabel(clock.duration))
                .foregroundStyle(Theme.gray400)
        }
        .font(Theme.font(17, .medium))
        .monospacedDigit()
    }
}

/// The bar across the bottom: played in the accent, held ahead lighter, gaps at chapter starts.
private struct ProgressTrack: View {
    @ObservedObject var clock: PlayerClock
    @ObservedObject var scrub: PlayerScrubState
    let chapters: [PlayerChapter]
    let focused: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let share = { (seconds: Double) -> CGFloat in
                clock.duration > 0 ? CGFloat(min(max(seconds / clock.duration, 0), 1)) * width : 0
            }
            let playhead = scrub.target ?? clock.position
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(.white.opacity(0.35)).frame(width: share(clock.buffered))
                Capsule().fill(Theme.ring).frame(width: share(playhead))
                ForEach(chapters.dropFirst(), id: \.id) { chapter in
                    Rectangle()
                        .fill(Color.black)
                        .frame(width: Theme.px(3))
                        .offset(x: share(chapter.start) - Theme.px(1.5))
                }
                Circle()
                    .fill(.white)
                    .frame(width: Theme.px(14), height: Theme.px(14))
                    .offset(x: share(playhead) - Theme.px(7))
                    .opacity(focused || scrub.target != nil ? 1 : 0)
            }
            .frame(height: focused ? Theme.px(8) : Theme.px(4))
            .frame(maxHeight: .infinity)
        }
        .frame(height: Theme.px(16))
        .animation(Motion.ease(Motion.fast), value: focused)
        // Progression : linéaire court, hors scrub (évite de lutter contre le doigt/focus).
        .animation(
            scrub.target == nil ? Motion.linear(Motion.fast) : nil,
            value: clock.position
        )
        .accessibilityElement()
        .accessibilityValue(Text(progressAccessibilityValue))
    }

    private var progressAccessibilityValue: String {
        let playhead = scrub.target ?? clock.position
        let percent: Int
        if clock.duration > 0 {
            percent = Int((min(max(playhead / clock.duration, 0), 1) * 100).rounded())
        } else {
            percent = 0
        }
        return "\(percent) %"
    }
}

/// Vignette scrub isolée — ne reconstruit pas toute la chrome quand `preview` arrive.
private struct ScrubPreviewOverlay: View {
    @ObservedObject var clock: PlayerClock
    @ObservedObject var scrub: PlayerScrubState

    private static let previewWidth = Theme.px(240)
    private static let previewHeight = Theme.px(210)

    var body: some View {
        if let target = scrub.target {
            GeometryReader { geometry in
                let width = geometry.size.width
                let at = clock.duration > 0 ? CGFloat(min(max(target / clock.duration, 0), 1)) * width : 0
                let x = min(max(at - Self.previewWidth / 2, 0), max(width - Self.previewWidth, 0))
                VStack(spacing: Theme.px(6)) {
                    if let image = scrub.preview {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: Self.previewWidth, height: Self.previewWidth * 9 / 16)
                            .background(Color.black)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                                .stroke(.white.opacity(0.6), lineWidth: Theme.px(1.5)))
                    }
                    HStack(spacing: Theme.px(8)) {
                        Text(playerClockLabel(target)).monospacedDigit()
                        if scrub.speed != 0 {
                            HStack(spacing: Theme.px(4)) {
                                Image(systemName: scrub.speed > 0 ? "forward.fill" : "backward.fill")
                                Text(verbatim: "\(abs(scrub.speed))×").monospacedDigit()
                            }
                            .foregroundStyle(Theme.gray200)
                        }
                    }
                    .font(Theme.font(Theme.base, .semibold))
                    .padding(.horizontal, Theme.px(12))
                    .padding(.vertical, Theme.px(5))
                    .background(Capsule().fill(.black.opacity(0.7)))
                }
                .frame(width: Self.previewWidth, height: Self.previewHeight, alignment: .bottom)
                .offset(x: x, y: -Self.previewHeight - Theme.px(8))
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

/// The skip button over the video: white on dark, filling white with focus.
private struct SkipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.base, .semibold))
                .foregroundStyle(focused ? .black : .white)
                .padding(.horizontal, Theme.px(18))
                .frame(height: Theme.px(44))
                .background(Capsule().fill(focused ? Color.white : Color.black.opacity(0.65)))
                .overlay(Capsule().stroke(.white.opacity(focused ? 0 : 0.4), lineWidth: Theme.px(1)))
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}

/// The big white play button.
private struct BigPlayStyle: ButtonStyle {
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, caption: caption)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label
        let caption: String?

        var body: some View {
            VStack(spacing: Theme.px(4)) {
                label
                    .font(.system(size: Theme.px(20), weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: Theme.px(52), height: Theme.px(52))
                    .background(Circle().fill(.white))
                    .focusLift(.button)
                if let caption {
                    Text(caption)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(focused ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

/// A bare icon in the control row, lit and ringed when focused ; libellé 24 pt au focus.
private struct ControlIconStyle: ButtonStyle {
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, caption: caption)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let caption: String?

        var body: some View {
            VStack(spacing: Theme.px(4)) {
                label
                    .font(.system(size: Theme.px(22), weight: .regular))
                    .foregroundStyle(focused ? Color.white : Color.white.opacity(0.85))
                    .frame(width: Theme.px(44), height: Theme.px(44))
                    .background(Circle().fill(focused ? Color.white.opacity(0.16) : .clear))
                    .focusRing(focused)
                if let caption {
                    Text(caption)
                        .font(Theme.font(Theme.sm, .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .opacity(focused ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
            .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
            .modifier(PlayerControlA11yLabel(caption: caption))
        }
    }
}

private struct PlayerControlA11yLabel: ViewModifier {
    let caption: String?
    func body(content: Content) -> some View {
        if let caption {
            content.accessibilityLabel(Text(caption))
        } else {
            content
        }
    }
}

/// A list beside the video: audio and subtitles, or chapters.
private struct PlayerPanelView: View {
    @EnvironmentObject private var session: Session
    @ObservedObject var model: PlayerModel
    let panel: PlayerPanel
    /// Plays another episode, from the Episodes panel.
    let play: (Item) -> Void
    let done: () -> Void
    @State private var episodes: [Item] = []
    @EnvironmentObject private var prefs: Preferences
    /// Subtitles in other languages, which List only my languages keeps under More languages.
    @State private var allLanguages = false

    /// The subtitles listed: with List only my languages, those in the user's languages, without a
    /// language, and the one on; the rest wait under More languages.
    private var listedSubtitles: [TrackInfo] {
        guard prefs.listOnlyMyLanguages == true, !allLanguages else { return model.subtitleTracks }
        let mine = model.tracks.subtitleLanguages
        return model.subtitleTracks.filter { track in
            track.id == model.activeSubtitle || LanguageCodes.normal(track.language) == nil
                || mine.contains { LanguageCodes.same($0, track.language) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.px(20)) {
                switch panel {
                case .tracks:
                    group(L("Subtitles")) {
                        row(L("Off"), on: model.activeSubtitle == nil) { model.selectSubtitle(nil) }
                        ForEach(listedSubtitles) { track in
                            row(label(track), on: track.id == model.activeSubtitle) { model.selectSubtitle(track.id) }
                        }
                        if listedSubtitles.count < model.subtitleTracks.count {
                            row(L("More languages"), on: false) { allLanguages = true }
                        }
                    }
                case .audio:
                    group(L("Audio")) {
                        if model.audioTracks.isEmpty {
                            Text(L("This version has one audio track."))
                                .font(Theme.font(Theme.sm))
                                .foregroundStyle(Theme.gray400)
                                .padding(.horizontal, Theme.px(12))
                                .focusable()
                        }
                        ForEach(model.audioTracks) { track in
                            row(label(track), detail: audioDetail(track), on: track.id == model.activeAudio) {
                                model.selectAudio(track.id)
                            }
                        }
                    }
                case .chapters:
                    group(L("Chapters")) {
                        ForEach(model.chapters, id: \.id) { chapter in
                            ChapterRow(model: model, chapter: chapter, time: clock(chapter.start)) {
                                model.seek(to: chapter.start)
                                done()
                            }
                        }
                    }
                case .sync:
                    group(L("Subtitles")) {
                        stepper(model.subtitleDelay, step: 0.1) { model.setSubtitleDelay($0) }
                    }
                    group(L("Audio")) {
                        stepper(model.audioDelay, step: 0.05) { model.setAudioDelay($0) }
                    }
                    Text(L("Later shows subtitles, or plays the sound, after the picture; earlier, before it. Kept for this title."))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                case .episodes:
                    group(model.request.item.parentIndexNumber.map { L("Season %@", "\($0)") } ?? L("Episodes")) {
                        if episodes.isEmpty { ProgressView().frame(maxWidth: .infinity) }
                        ForEach(episodes) { episode in
                            row(episode.displayTitle, detail: episode.userData?.played == true ? L("Watched") : episode.timeLeft,
                                on: episode.id == model.request.item.id) {
                                if episode.id != model.request.item.id { play(episode) }
                            }
                        }
                    }
                case .quality:
                    group(L("Quality")) {
                        ForEach(model.twitchQualities) { quality in
                            row(
                                twitchQualityLabel(quality),
                                detail: twitchQualityDetail(quality),
                                on: quality.id == model.selectedTwitchQualityID
                            ) {
                                model.selectTwitchQuality(quality)
                                done()
                            }
                        }
                    }
                }
            }
            .padding(Theme.px(20))
        }
        .frame(width: Theme.px(400))
        .frame(maxHeight: .infinity)
        .background(Color(white: 11 / 255).opacity(0.95))
        .focusSection()
        .onExitCommand(perform: done)
        .task(id: panel) { if panel == .episodes { await loadEpisodes() } }
    }

    /// Épisodes de la saison courante via meta Stremio.
    private func loadEpisodes() async {
        let item = model.request.item
        guard item.isEpisode, let season = item.parentIndexNumber else { return }
        let seriesID = item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID)
        let addons = session.services.installed
        guard let meta = try? await session.services.metas.meta(type: "series", id: seriesID, addons: addons) else { return }
        episodes = StremioLibraryBridge.episodes(
            from: meta,
            season: season,
            library: session.services.library.item(id: meta.id)
        )
    }

    /// Earlier, the value, later, and back to zero.
    private func stepper(_ value: Double, step: Double, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: Theme.px(8)) {
            Button { set(value - step) } label: { Image(systemName: "minus") }
                .buttonStyle(ControlIconStyle())
            Text(value == 0 ? L("In sync") : String(format: "%+.2f s", value))
                .font(Theme.font(Theme.base, .semibold))
                .monospacedDigit()
                .frame(minWidth: Theme.px(110))
            Button { set(value + step) } label: { Image(systemName: "plus") }
                .buttonStyle(ControlIconStyle())
            Button(L("Reset")) { set(0) }
                .buttonStyle(SoftPillStyle())
                .disabled(value == 0)
        }
        .padding(.horizontal, Theme.px(8))
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            Text(title)
                .font(Theme.font(Theme.sm, .semibold))
                .foregroundStyle(Theme.gray400)
                .padding(.horizontal, Theme.px(12))
                .padding(.bottom, Theme.px(4))
            content()
        }
    }

    private func row(_ text: String, detail: String? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.px(10)) {
                Image(systemName: "checkmark")
                    .font(.system(size: Theme.px(13), weight: .semibold))
                    .opacity(on ? 1 : 0)
                Text(text).font(Theme.font(15)).lineLimit(1)
                Spacer(minLength: Theme.px(8))
                if let detail {
                    Text(detail).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400).monospacedDigit()
                }
            }
            .padding(.horizontal, Theme.px(12))
            .frame(height: Theme.px(40))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PanelRowStyle())
    }

    private func twitchQualityLabel(_ quality: TwitchStreamQuality) -> String {
        if quality.isAuto { return L("Auto") }
        if quality.isAudioOnly { return L("Audio only") }
        return quality.label
    }

    private func twitchQualityDetail(_ quality: TwitchStreamQuality) -> String? {
        if quality.isAuto || quality.isAudioOnly { return nil }
        guard let bandwidth = quality.bandwidth, bandwidth > 0 else { return nil }
        let mbps = Double(bandwidth) / 1_000_000
        return String(format: "%.1f Mbps", mbps)
    }

    /// What tells audio tracks apart besides their language: the format, channels, Atmos or DTS:X,
    /// and commentary or audio description.
    private func audioDetail(_ track: TrackInfo) -> String? {
        let codecs = ["truehd": "TrueHD", "eac3": "DD+", "ac3": "DD", "dts": "DTS",
                      "aac": "AAC", "flac": "FLAC", "opus": "Opus", "mp3": "MP3", "pcm_s16le": "PCM", "pcm_s24le": "PCM"]
        var parts: [String] = []
        if let codec = codecs[track.codec.lowercased()] { parts.append(codec) }
        if track.isAtmos { parts.append("Atmos") } else if track.isDTSX { parts.append("DTS:X") }
        switch track.channels {
        case 1: parts.append(L("Mono"))
        case 2: parts.append(L("Stereo"))
        case 6: parts.append("5.1")
        case 8: parts.append("7.1")
        case let count where count > 2: parts.append(L("%@ ch", "\(count)"))
        default: break
        }
        if track.isCommentary { parts.append(L("Commentary")) }
        if track.isVisualImpaired { parts.append(L("Audio description")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func label(_ track: TrackInfo) -> String {
        var parts: [String] = []
        if !track.name.isEmpty { parts.append(track.name) }
        if let language = track.language, !language.isEmpty, !track.name.localizedCaseInsensitiveContains(language) {
            parts.append(AppLanguage.locale.localizedString(forLanguageCode: language) ?? language)
        }
        if track.isForced { parts.append(L("Forced")) }
        if track.isExternal { parts.append(L("Addon")) }
        return parts.isEmpty ? L("Track %@", "\(track.id)") : parts.joined(separator: " · ")
    }

    private func clock(_ seconds: Double) -> String {
        let total = Int(seconds)
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Overlay live léger : nom chaîne, badges flux, now/next, progression EPG (lookup O(1), tick 30 s).
private struct ChannelLiveOverlay: View {
    @ObservedObject private var iptv = IPTVStore.shared
    @ObservedObject var engine: AetherEngine
    let channelId: String
    let item: Item

    var body: some View {
        let _ = iptv.catalogRevision
        let liveReady = !iptv.isChangingChannel
        let streamBadges = IPTVStreamLabels.badges(
            channelName: item.name ?? "",
            width: liveReady ? Int(engine.sourceVideoWidth) : 0,
            height: liveReady ? Int(engine.sourceVideoHeight) : 0,
            codecName: liveReady ? engine.sourceVideoCodecName : nil
        )
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let pair = iptv.nowAndNext(for: channelId, at: context.date)
            let nowTitle = pair.now?.title ?? item.currentProgram?.name
            let nextTitle = pair.next?.title
            let start = pair.now?.start ?? item.currentProgram?.starts
            let end = pair.now?.end ?? item.currentProgram?.ends
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                HStack(alignment: .center, spacing: Theme.px(10)) {
                    Text(item.name ?? "")
                        .font(Theme.font(17, .semibold))
                        .lineLimit(1)
                    ForEach(streamBadges, id: \.self) { badge in
                        Text(badge)
                            .font(Theme.font(Theme.xs, .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, Theme.px(8))
                            .padding(.vertical, Theme.px(3))
                            .background(Capsule().fill(Color.white.opacity(0.16)))
                    }
                }
                Text(L("Now: %@", nowTitle ?? L("Live")))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(1)
                if let nextTitle {
                    Text(L("Next: %@", nextTitle))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.15))
                        Capsule().fill(Theme.brand500)
                            .frame(
                                width: geometry.size.width * airedShare(from: start, to: end, now: context.date)
                            )
                    }
                }
                .frame(width: Theme.px(280), height: Theme.px(4))
                .padding(.top, Theme.px(2))
            }
            .frame(maxWidth: Theme.px(520), alignment: .leading)
            .transition(.opacity)
            .animation(Motion.ease(Motion.base), value: channelId)
        }
    }
}

private struct PanelRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        let label: Label

        var body: some View {
            label
                .foregroundStyle(focused ? Color.black : Color.white)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                        .fill(focused ? Color.white : Color.clear)
                )
        }
    }
}

/// A chapter with its picture: the server's, else a frame or trickplay thumbnail the model makes.
private struct ChapterRow: View {
    @ObservedObject var model: PlayerModel
    let chapter: PlayerChapter
    let time: String
    let action: () -> Void
    @State private var picture: CGImage?

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.px(12)) {
                ZStack {
                    Color(white: 0.12)
                    if let url = chapter.image {
                        CachedImage(url: url) { phase in
                            if case .success(let image) = phase { image.resizable().aspectRatio(contentMode: .fill) }
                        }
                    } else if let picture {
                        Image(decorative: picture, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    }
                }
                .frame(width: Theme.px(112), height: Theme.px(63))
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(6), style: .continuous))
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(chapter.name.isEmpty ? L("Chapter %@", "\(chapter.id + 1)") : chapter.name)
                        .font(Theme.font(15)).lineLimit(2)
                    Text(time).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400).monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.px(8))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PanelRowStyle())
        .task(id: chapter.id) {
            // A little in, past a chapter's opening black.
            if chapter.image == nil { picture = await model.picture(at: chapter.start + 2) }
        }
    }
}
