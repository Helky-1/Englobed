import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit

/// One engine for the app's life, as AetherEngine is built to be reused across titles.
@MainActor
enum SharedEngine {
    private static var cached: AetherEngine?
    private static var cachedError: Error?

    /// Crée ou renvoie le moteur partagé. Échec → erreur (pas de crash).
    static func resolve() throws -> AetherEngine {
        if let cached { return cached }
        if let cachedError { throw cachedError }
        do {
            let engine = try AetherEngine()
            // Nothing else here plays sound, so the session is released when playback ends.
            engine.deactivatesAudioSessionOnStop = true
            cached = engine
            return engine
        } catch {
            cachedError = error
            throw error
        }
    }
}

/// Horloge lecture isolée — seule la barre / labels s’abonnent (pas toute la chrome à ~4 Hz).
@MainActor
final class PlayerClock: ObservableObject {
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var buffered: Double = 0

    func setPosition(_ time: Double, force: Bool = false, minDelta: Double = 0.2) {
        if force || abs(position - time) >= minDelta {
            position = time
        }
    }

    func setDuration(_ value: Double) {
        if duration != value { duration = value }
    }

    func setBuffered(_ value: Double, minDelta: Double = 0.5) {
        if abs(buffered - value) >= minDelta { buffered = value }
    }
}

/// Scrub / preview isolés — ticks 200 ms et `CGImage` hors du `objectWillChange` de `PlayerModel`.
@MainActor
final class PlayerScrubState: ObservableObject {
    @Published private(set) var target: Double?
    @Published private(set) var preview: CGImage?
    @Published private(set) var speed = 0

    func setTarget(_ value: Double?) {
        if target != value { target = value }
    }

    func setPreview(_ image: CGImage?) {
        preview = image
    }

    func setSpeed(_ value: Int) {
        if speed != value { speed = value }
    }

    func clear() {
        target = nil
        preview = nil
        speed = 0
    }
}

/// Plays one request and reports it to the server as the web app's `PlaybackReporter` does.
///
/// AetherEngine 7.78.0 : `LoadOptions` live = `isLive`, `dvrWindowSeconds`, `liveJoinProfile`,
/// `liveEdgeCushionSeconds`, `nativeRemoteHLS`, `httpHeaders`, `displayCriteriaOwner`, désentrelacement.
/// `stop(resetDisplayCriteria:finalTeardown:)` → `.idle`, ferme session/réseau ; `false` garde HDMI.
/// `load` appelle `stopInternal` avant la nouvelle source. Après `stop`/`load` : buffering/1ʳᵉ image à false.
/// Pipeline : `$videoRoute` (remoteBypass/loopback/software). Live-only (`dvrWindowSeconds=nil`) = fenêtre
/// glissante avec éviction (pas de soft-reload app). Pas d’API d’éviction live séparée hors ces options.
@MainActor
final class PlayerModel: ObservableObject {
    /// Progression / durée / buffer — observer `clock`, pas le modèle entier.
    let clock = PlayerClock()
    /// Cible scrub + vignette — observer `scrubState` pendant un scrub uniquement.
    let scrubState = PlayerScrubState()

    @Published private(set) var paused = false
    /// The title has played: until then the shared engine can still hold the last one's length
    /// and position, which the next episode's offer mustn't read.
    @Published private(set) var started = false {
        didSet { if started != oldValue { refreshSkipCursor() } }
    }
    @Published private(set) var waiting = true {
        didSet { if waiting != oldValue { refreshSkipCursor() } }
    }
    /// Lecture seule via `clock` — non `@Published` pour ne pas invalider la chrome à chaque tick.
    var position: Double {
        get { clock.position }
        set { clock.setPosition(newValue, force: true) }
    }
    var duration: Double {
        get { clock.duration }
        set { clock.setDuration(newValue) }
    }
    @Published private(set) var audioTracks: [TrackInfo] = []
    @Published private(set) var subtitleTracks: [TrackInfo] = []
    @Published private(set) var activeAudio: Int?
    @Published private(set) var activeSubtitle: Int?
    @Published private(set) var failure: String? {
        didSet { if failure != oldValue { refreshSkipCursor() } }
    }
    @Published private(set) var finished = false
    /// The file's chapters, or the server's where the file has none, with pictures where there are.
    @Published private(set) var chapters: [PlayerChapter] = []
    private var fileChapters: [ChapterInfo] = []
    private var serverChapters: [PlayerChapter] = []
    /// The server's trickplay sheet for this version, and the sheets fetched so far.
    private var trickplay: (sheet: TrickplaySheet, width: Int)?
    private var sheets: [Int: CGImage] = [:]
    /// How far ahead of the start the stream is held, in seconds.
    var buffered: Double {
        get { clock.buffered }
        set { clock.setBuffered(newValue, minDelta: 0) }
    }
    @Published private(set) var speed: Double = 1
    @Published private(set) var fit: Fit = .fit
    /// Intros, recaps et génériques : chapitres fichier et/ou IntroDB.
    @Published private(set) var segments: [MediaSegment] = [] {
        didSet { refreshSkipCursor() }
    }
    /// Segment skip visible (milestone) — change seulement à l’entrée / sortie de zone.
    @Published private(set) var activeSkipSegment: MediaSegment?
    /// Seuil « up next » atteint — booléen stable, pas un tick d’horloge.
    @Published private(set) var upNextEligible = false
    /// Scrub en cours (début/fin seulement) — la chrome s’en sert sans suivre chaque `target`.
    @Published private(set) var isScrubbing = false {
        didSet { if isScrubbing != oldValue { refreshSkipCursor() } }
    }
    /// The episode after this one, which the up next offer plays.
    @Published private(set) var nextEpisode: Item? {
        didSet { refreshSkipCursor() }
    }
    /// What the pause screen says about the title, read where the item came without it.
    @Published private(set) var overview: String?
    /// Seconds the subtitles are shown later (negative: earlier) than the file says.
    @Published private(set) var subtitleDelay: Double = 0
    /// Seconds the sound is held back (negative: brought forward) against the picture.
    @Published private(set) var audioDelay: Double = 0
    /// Qualités HLS Twitch (Auto + ladder), quand le live en expose.
    @Published private(set) var twitchQualities: [TwitchStreamQuality] = []
    @Published private(set) var selectedTwitchQualityID: String = TwitchStreamQuality.auto.id
    /// Anti-pub Twitch (Usher) — observer `adBlock`, pas le modèle entier.
    let adBlock = TwitchAdBlockState()
    /// Segments skip déjà passés / sautés / timeout — gérés ici pour reclaim O(1) hors chrome.
    private var consumedSegmentIDs: Set<String> = []
    /// Temps moteur brut (chaque tick) — le seuil UI de `clock` peut ignorer les micro-deltas.
    private var rawPosition: Double = 0
    /// Offre up-next : `"off"` | `"credits"` | lead avant la fin.
    private let nextPrompt: String
    private let nextLead: Double

    func setSubtitleDelay(_ seconds: Double) {
        subtitleDelay = (seconds * 10).rounded() / 10
        overlay.delay = subtitleDelay
    }

    func setAudioDelay(_ seconds: Double) {
        audioDelay = (seconds * 100).rounded() / 100
        engine.setAudioDelay(audioDelay)
    }

    enum Fit: String, CaseIterable {
        case fit = "Fit", crop = "Crop", stretch = "Stretch"

        var gravity: AVLayerVideoGravity {
            switch self {
            case .fit: return .resizeAspect
            case .crop: return .resizeAspectFill
            case .stretch: return .resize
            }
        }
    }

    let engine: AetherEngine
    let overlay: SubtitleOverlayView
    /// Remplacé au zap doux (`switchLiveChannel`) sans recreer le modèle ni la `VideoSurface`.
    @Published private(set) var request: PlayRequest
    /// A channel or another source with no end: played at its live edge, with no seeking.
    let isLive: Bool
    private var bag = Set<AnyCancellable>()
    private var loadTask: Task<Void, Never>?
    private var startupWatch: Task<Void, Never>?
    private var progressTimer: Timer?
    private var stopped = false
    private var loadBeganAt: TimeInterval?
    /// Incrémenté à chaque `beginLoad`. Un `.ended` / `.error` d’une génération antérieure est ignoré.
    private var loadGeneration: UInt64 = 0
    /// Génération dont le `load` a abouti : seule elle accepte un état terminal.
    private var committedGeneration: UInt64 = 0
    /// Premier événement de `engine.$state` : valeur rejouée à l’abonnement (flux précédent).
    private var ignoreInitialState = true
    /// Dernière génération déjà prise en charge par `failOrRecoverLive` (évite sink + catch).
    private var recoveryGeneration: UInt64?
    /// Reprise max-connections / repli HLS / reconnexion live lancée hors de `loadTask`.
    private var recoveryTask: Task<Void, Never>?
    /// Watchdog tampon bloqué (> 12 s après un `.playing`).
    private var stallWatch: Task<Void, Never>?
    private var didLogFirstFrame = false
    /// Dernière URL live réellement chargée (repli HLS compris), pour « Réessayer ».
    private var activeLiveURL: URL?
    /// Chaîne live déjà démarrée au moins une fois dans cette session lecteur.
    private var livePlaybackEstablished = false
    /// Compteur de reprises mid-stream (remis à zéro après 30 s stables via la politique).
    private var liveReconnectAttempt = 0
    /// Début de la plage de lecture stable (après `.playing` sans coupure).
    private var liveStableBeganAt: Date?
    /// Stremio library sync: position/duration in seconds, `immediate` skips debounce.
    var onProgress: ((Double, Double, Bool) -> Void)?
    /// Next episode via meta Stremio.
    var resolveNextEpisode: (() async -> Item?)?

    /// The account's track rules with the show's pick, and whether a pick here is remembered.
    let tracks: TrackRules
    private let baseTracks: TrackRules
    private let remember: (audio: Bool, subtitles: Bool)
    private let audioShaping: AudioShaping
    private let defaultAudioDelay: Double
    /// Live TV's display matching: whether a channel switches the TV's frame rate, and its range.
    private let liveDisplay: (rate: Bool, range: Bool)
    /// Display criteria this player wrote itself, which it clears as it stops.
    private var wroteCriteria = false
    /// Derniers critères écrits par l’hôte (évite une renégociation HDMI inutile au zap).
    private var lastHostDisplayCriteria: DisplayCriteriaSnapshot?
    /// Dernière image capturée avant `engine.stop` au zap — masque le trou noir jusqu’à la 1ʳᵉ frame.
    @Published private(set) var zapFreezeImage: UIImage?
    /// Vue vidéo liée par `VideoSurface` (snapshot freeze).
    weak var boundVideoView: UIView?
    /// The audio stream picked before the load, where the server describes the streams.
    private var audioStreamIndex: Int32?
    private let speakers: SpatialSpeakerLayout?
    private let animeUpscaling: Bool
    private let rules: PlayerRules
    /// Plan de démarrage (ShowPicks / Stremio / anime) — tout faux pour une chaîne IPTV.
    private var startupPlan: LiveStartupPlan
    /// User-Agent IPTV optionnel (`iptv.userAgent`, vide = défaut moteur).
    private var iptvUserAgent: String
    /// Segments IntroDB (ou legacy serveur), avant fusion avec les chapitres du fichier.
    private var serverSegments: [MediaSegment] = []
    private var twitchMasterURL: URL?
    /// Options du dernier load live, réutilisées pour un changement de qualité.
    private var liveLoadOptions: LoadOptions?
    /// Ignore un `.ended` transitoire pendant un reload de qualité Twitch.
    private var reloadingQuality = false
    /// Prefetch IntroDB de l’épisode suivant (une fois au-delà de 70 %).
    private var didPrefetchNextIntro = false
    private var didLogChapterFallback = false
    private var extrasTask: Task<Void, Never>?
    private var adMonitorTask: Task<Void, Never>?
    private var volumeBeforeAd: Float?
    private var twitchAdMonitorURL: URL?
    private var didSeekTwitchVodDelay = false
    /// Zap doux en cours : ignore un `.ended` / reset HDMI entre deux chaînes.
    private var switchingLiveChannel = false

    init(request: PlayRequest, engine: AetherEngine, tracks: TrackRules = TrackRules(),
         baseTracks: TrackRules = TrackRules(),
         remember: (audio: Bool, subtitles: Bool) = (true, true), audioShaping: AudioShaping = AudioShaping(),
         audioDelay: Double = 0,
         liveDisplay: (rate: Bool, range: Bool) = (true, true),
         look: SubtitleLook = SubtitleLook(), speakers: SpatialSpeakerLayout? = .l714, animeUpscaling: Bool = false,
         rules: PlayerRules = PlayerRules(),
         nextPrompt: String = "off", nextLead: Double = 30,
         startupPlan: LiveStartupPlan? = nil,
         iptvUserAgent: String = "") {
        self.request = request
        self.engine = engine
        isLive = request.source.isInfiniteStream == true || request.item.isChannel
        self.tracks = tracks
        self.baseTracks = baseTracks
        self.remember = remember
        self.audioShaping = audioShaping
        defaultAudioDelay = audioDelay
        self.liveDisplay = liveDisplay
        self.speakers = speakers
        self.animeUpscaling = animeUpscaling
        self.rules = rules
        self.nextPrompt = nextPrompt
        self.nextLead = nextLead
        self.startupPlan = startupPlan ?? LiveStartupPlan.make(
            isChannel: request.item.isChannel,
            isTrailer: request.isTrailer,
            hasStremioAuth: false,
            animeUpscaling: animeUpscaling
        )
        self.iptvUserAgent = iptvUserAgent
        overlay = SubtitleOverlayView()
        overlay.look = look
        baseLook = look
        twitchQualities = request.twitchQualities
        selectedTwitchQualityID = request.twitchQualityID ?? TwitchStreamQuality.auto.id
        twitchMasterURL = request.twitchMasterURL
        twitchAdMonitorURL = request.twitchAdMonitorURL
        observe()
    }

    /// Zap doux applicable : modèle live IPTV encore actif (pas après `stop()` final).
    var canSwitchLiveChannel: Bool {
        !stopped && request.item.isChannel && isLive
    }

    private func observe() {
        engine.$state
            .sink { [weak self] state in
                guard let self else { return }
                // Équivalent `.dropFirst()` : CurrentValue rejoue l’état du flux précédent.
                if self.ignoreInitialState {
                    self.ignoreInitialState = false
                    return
                }
                switch state {
                case .playing:
                    self.started = true
                    self.setPaused(false)
                    self.reloadingQuality = false
                    self.startupWatch?.cancel()
                    self.startupWatch = nil
                    self.stallWatch?.cancel()
                    self.stallWatch = nil
                    if self.request.item.isChannel {
                        self.livePlaybackEstablished = true
                        self.liveStableBeganAt = Date()
                        ZapPhaseModel.shared.set(.idle)
                        IPTVStore.shared.notePlaybackSuccess(channelId: self.request.item.id)
                        IPTVStore.shared.logZap(
                            "playing",
                            fields: "pipeline=\(self.engine.videoRoute.rawValue)"
                        )
                        if !self.didLogFirstFrame, self.engine.hasFirstFrameReadyForDisplay {
                            self.didLogFirstFrame = true
                            IPTVStore.shared.logZap(
                                "first-frame",
                                fields: "pipeline=\(self.engine.videoRoute.rawValue)"
                            )
                            IPTVStore.shared.endZapTrace()
                        }
                        if self.engine.hasFirstFrameReadyForDisplay {
                            self.clearZapFreezeFrame()
                        }
                    }
                case .paused: self.setPaused(true)
                case .ended:
                    // Génération antérieure (stop / zap / repli) ou load pas encore commis.
                    guard self.committedGeneration > 0,
                          self.loadGeneration == self.committedGeneration else { return }
                    if self.reloadingQuality || self.switchingLiveChannel { return }
                    // Coupure mid-stream : reconnexion (créneau conservé) plutôt que fermer le lecteur.
                    if self.request.item.isChannel, self.isLive,
                       self.started || self.livePlaybackEstablished {
                        let generation = self.loadGeneration
                        self.recoveryTask?.cancel()
                        self.recoveryTask = Task { @MainActor in
                            await self.failOrRecoverLive(message: "stream ended", generation: generation)
                        }
                        return
                    }
                    // VOD / live non IPTV : `finished` → close → `stop()` → `endPlayback()`.
                    self.finished = true
                case .error(let message):
                    guard self.committedGeneration > 0,
                          self.loadGeneration == self.committedGeneration else { return }
                    if self.reloadingQuality { break }
                    AppLog.warn("player", "error: \(message)")
                    if self.request.item.isChannel {
                        let generation = self.loadGeneration
                        self.recoveryTask?.cancel()
                        self.recoveryTask = Task { @MainActor in
                            await self.failOrRecoverLive(message: message, generation: generation)
                        }
                    } else {
                        self.failure = AppLog.redact(message)
                    }
                default: break
                }
            }
            .store(in: &bag)
        Publishers.CombineLatest3(engine.$isBuffering, engine.$isSeeking, engine.$hasFirstFrameReadyForDisplay)
            .sink { [weak self] buffering, seeking, ready in
                guard let self else { return }
                let nextWaiting = buffering || seeking || !ready
                let becameWaiting = nextWaiting && !self.waiting
                let leftWaiting = !nextWaiting && self.waiting
                self.waiting = nextWaiting
                if becameWaiting, self.started, self.request.item.isChannel, self.failure == nil {
                    if case .reconnecting = ZapPhaseModel.shared.phase {
                        // Pastille reconnexion prioritaire sur « tampon ».
                    } else {
                        ZapPhaseModel.shared.set(.buffering)
                    }
                    self.armStallWatchdog()
                } else if leftWaiting {
                    self.stallWatch?.cancel()
                    self.stallWatch = nil
                    if self.started, self.request.item.isChannel,
                       ZapPhaseModel.shared.phase == .buffering {
                        ZapPhaseModel.shared.set(.idle)
                    }
                }
                if ready, self.started, self.isLive, !self.didLogFirstFrame, self.loadGeneration > 0 {
                    self.didLogFirstFrame = true
                    IPTVStore.shared.logZap(
                        "first-frame",
                        fields: "pipeline=\(self.engine.videoRoute.rawValue)"
                    )
                    IPTVStore.shared.endZapTrace()
                }
                if ready, self.loadGeneration > 0 {
                    self.clearZapFreezeFrame()
                }
            }
            .store(in: &bag)
        engine.clock.$currentTime
            .throttle(for: .milliseconds(250), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] time in
                guard let self else { return }
                self.rawPosition = time
                self.clock.setPosition(time)
                self.refreshSkipCursor()
                self.maybePrefetchNextIntro()
            }
            .store(in: &bag)
        engine.$duration.sink { [weak self] value in
            guard let self else { return }
            self.clock.setDuration(value)
            // The last chapter runs to the end, which a later duration moves.
            self.combineSegments()
            self.refreshSkipCursor()
            self.seekTwitchVodDelayIfNeeded(duration: value)
        }.store(in: &bag)
        engine.$mediaChapters.sink { [weak self] in
            self?.fileChapters = $0
            self?.mergeChapters()
        }.store(in: &bag)
        engine.clock.$bufferedPosition
            .throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] value in
                self?.clock.setBuffered(value)
            }
            .store(in: &bag)
        engine.$audioTracks.sink { [weak self] in self?.audioTracks = $0 }.store(in: &bag)
        engine.$subtitleTracks.sink { [weak self] in self?.subtitleTracks = $0 }.store(in: &bag)
        engine.$activeAudioTrackIndex.sink { [weak self] in self?.activeAudio = $0 }.store(in: &bag)
        engine.$activeSubtitleTrackIndex.sink { [weak self] in self?.activeSubtitle = $0 }.store(in: &bag)
        engine.$subtitleCues.sink { [weak self] in self?.overlay.setCues($0) }.store(in: &bag)
        engine.clock.$sourceTime.sink { [weak self] in self?.overlay.setTime($0) }.store(in: &bag)
        Publishers.CombineLatest(engine.$sourceVideoWidth, engine.$sourceVideoHeight)
            .sink { [weak self] width, height in
                guard let self else { return }
                let aspect = self.engine.sourceVideoPixelAspectRatio
                self.overlay.videoSize = CGSize(width: Double(width) * (aspect > 0 ? aspect : 1), height: Double(height))
            }
            .store(in: &bag)
    }

    func start() {
        guard loadTask == nil else { return }
        let resolved = request.source.path.flatMap(URL.init(string:))
        guard let url = resolved, isPlayablePlaybackURL(url) else {
            failure = L("This version has no address to play.")
            return
        }
        let options = makeLoadOptions()
        if isLive { liveLoadOptions = options }

        // The engine is shared: a title starts at the usual delay, whatever the last one was set to.
        audioDelay = defaultAudioDelay
        overview = request.item.overview
        // IntroDB en parallèle du load — ne retarde jamais le démarrage du flux.
        extrasTask?.cancel()
        if startupPlan.loadExtras {
            extrasTask = Task { [weak self] in await self?.loadExtras() }
        }
        beginLoad(url: url, options: options, reportStart: true)
    }

    /// Ferme le flux live sans détruire le modèle / la vue / les abonnements, ni remettre HDMI à `nil`.
    /// Appeler **avant** `endPlayback` puis `makePlayRequest` (ordre barrière anti-ban).
    func prepareLiveChannelSwitch() {
        guard canSwitchLiveChannel else { return }
        switchingLiveChannel = true
        recoveryTask?.cancel()
        loadTask?.cancel()
        startupWatch?.cancel()
        startupWatch = nil
        stallWatch?.cancel()
        stallWatch = nil
        progressTimer?.invalidate()
        progressTimer = nil
        extrasTask?.cancel()
        stopTwitchAdMonitor(restoreVolume: true)
        // Invalide la génération courante avant `stop` : le `.ended` ne ferme pas l’écran.
        loadGeneration &+= 1
        committedGeneration = 0
        // Masque la surface noire pendant le trou stop → 1ʳᵉ frame.
        captureZapFreezeFrame()
        // Handoff : ferme la session/réseau, garde HDMI + host/vue liés pour le prochain `load`.
        // (`finalTeardown` reste false — défaut = `resetDisplayCriteria` — pour ne pas détruire la surface.)
        engine.stop(resetDisplayCriteria: false)
        IPTVStore.shared.endPlayback()
        IPTVStore.shared.logZap("closed", fields: "soft=1")
        started = false
        failure = nil
        finished = false
        waiting = true
        didLogFirstFrame = false
        recoveryGeneration = nil
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        audioTracks = []
        subtitleTracks = []
        activeAudio = nil
        activeSubtitle = nil
        overlay.clear()
    }

    /// Snapshot opaque de la dernière image affichée (best-effort ; no-op si la vue est vide).
    private func captureZapFreezeFrame() {
        guard let view = boundVideoView, view.bounds.width > 1, view.bounds.height > 1 else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = view.window?.screen.scale ?? 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(bounds: view.bounds, format: format)
        let image = renderer.image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
        }
        guard image.size.width > 1, image.size.height > 1 else { return }
        zapFreezeImage = image
        // Appliquer tout de suite (avant `engine.stop`) — SwiftUI peut peindre trop tard.
        applyZapFreezeToBoundView(image)
    }

    func clearZapFreezeFrame() {
        guard zapFreezeImage != nil else { return }
        zapFreezeImage = nil
        applyZapFreezeToBoundView(nil)
    }

    private func applyZapFreezeToBoundView(_ image: UIImage?) {
        guard let video = boundVideoView,
              let freeze = video.superview?.viewWithTag(1002) as? UIImageView else { return }
        freeze.image = image
        freeze.isHidden = image == nil
    }

    /// Reprend sur une nouvelle chaîne en réutilisant moteur, vue et `bag` (créneau déjà tenu).
    func switchLiveChannel(to request: PlayRequest) {
        guard !stopped, request.item.isChannel else {
            switchingLiveChannel = false
            return
        }
        let resolved = request.source.path.flatMap(URL.init(string:))
        guard let url = resolved, isPlayablePlaybackURL(url) else {
            markChannelSwitchFailed(L("This channel didn't play."))
            return
        }
        self.request = request
        overview = request.item.overview
        startupPlan = LiveStartupPlan.make(
            isChannel: true, isTrailer: false, hasStremioAuth: false, animeUpscaling: animeUpscaling
        )
        iptvUserAgent = Self.storedIPTVUserAgent()
        let options = makeLoadOptions()
        liveLoadOptions = options
        switchingLiveChannel = false
        beginLoad(url: url, options: options, reportStart: false)
    }

    /// Échec après `prepareLiveChannelSwitch` (URL / barrière) — garde le modèle pour un prochain zap.
    func markChannelSwitchFailed(_ message: String) {
        switchingLiveChannel = false
        failure = message
        waiting = false
        started = false
        clearZapFreezeFrame()
    }

    private static func storedIPTVUserAgent() -> String {
        let custom = UserDefaults.standard.dictionary(forKey: "englobed.prefs.custom") as? [String: String]
        return custom?["iptv.userAgent"] ?? ""
    }

    private static func storedLiveStability() -> LiveStabilityProfile {
        let custom = UserDefaults.standard.dictionary(forKey: "englobed.prefs.custom") as? [String: String]
        let raw = custom?["iptv.liveStability"] ?? LiveStabilityProfile.balanced.rawValue
        return LiveStabilityProfile(rawValue: raw) ?? .balanced
    }

    /// Libellé court de la qualité Twitch courante (barre + panneau).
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

    private func makeLoadOptions() -> LoadOptions {
        var options = LoadOptions()
        var headers = request.source.requiredHttpHeaders ?? [:]
        // User-Agent optionnel IPTV uniquement (vide = comportement moteur actuel).
        if request.item.isChannel {
            let agent = iptvUserAgent.trimmingCharacters(in: .whitespacesAndNewlines)
            if !agent.isEmpty { headers["User-Agent"] = agent }
        }
        options.httpHeaders = headers
        // The engine writes the display criteria itself, following the Apple TV's Match Content setting.
        options.matchContentEnabled = Self.window?.avDisplayManager.isDisplayCriteriaMatchingEnabled ?? true
        // Serves Dolby Vision profile 8 as profile 5 on a TV without Dolby Vision; ignored on one with it.
        options.forceDolbyVisionOnNonDVDisplay = true
        options.externalSubtitles = serverSubtitles()
        // Prefer French audio when present; no default subtitle (annexe A.6 / spec EnglobeD).
        let streams = request.source.mediaStreams ?? []
        var audioLangs = tracks.audioLanguages
        if !audioLangs.contains(where: { $0.lowercased().hasPrefix("fr") }) {
            audioLangs = ["fra", "fr", "fre"] + audioLangs
        }
        options.preferredAudioLanguages = audioLangs
        let audio = tracks.audioStream(in: streams)
        audioStreamIndex = audio?.index.map(Int32.init)
        // Aucun sous-titre par défaut.
        options.preferredSubtitleLanguages = []
        options.initialSubtitleTrackID = nil
        _ = streams
        // Sound shaped as the Apple TV's settings ask, and its usual delay.
        options.audioShaping = audioShaping
        options.audioDelaySeconds = defaultAudioDelay
        // TrueHD Atmos and DTS:X with their heights, rendered for the receiver's speakers and sent to it
        // as Dolby MAT (tvOS 26 and later); off, they play as their 7.1 channels.
        options.objectAudioRendering = speakers.map { .render($0) } ?? .off
        options.isLive = isLive
        if isLive {
            // Live-only : fenêtre glissante + éviction moteur (pas de DVR / soft-reload app).
            options.dvrWindowSeconds = nil
            // Host sticky : l’app pose HDMI une fois, puis ne renégocie plus au zap (pas de logo HDR).
            options.displayCriteriaOwner = .host
        }
        // Stabilité du direct : chaînes IPTV seulement. Lu à chaque load / zap (pas en cours de lecture).
        if request.item.isChannel, !request.item.isTwitchStream {
            let values = LiveStabilityProfile.engineValues(for: Self.storedLiveStability())
            if let join = values.joinProfile {
                options.liveJoinProfile = join == .fastZap ? .fastZap : .standard
            }
            if let cushion = values.edgeCushionSeconds {
                options.liveEdgeCushionSeconds = cushion
            }
        }
        // Twitch Enhanced Broadcasting (Gotaga, etc.) sert du HLS fMP4 (`#EXT-X-MAP` + `.mp4`).
        // L’ingest live d’AetherEngine ne gère que du MPEG-TS → `unsupportedSegmentFormat`.
        // AVPlayer via `nativeRemoteHLS` lit les deux formes (TS classique et fMP4).
        if request.item.isTwitchStream {
            options.nativeRemoteHLS = true
        }
        return options
    }

    private func reloadLive(url: URL) {
        reloadingQuality = true
        failure = nil
        finished = false
        waiting = true
        loadTask?.cancel()
        progressTimer?.invalidate()
        progressTimer = nil
        // Ne pas appeler stop() ici : le `.ended` fermerait le PlayerScreen.
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        beginLoad(url: url, options: options, reportStart: false)
    }

    private func beginLoad(url: URL, options: LoadOptions, reportStart: Bool) {
        loadGeneration &+= 1
        didLogFirstFrame = false
        let generation = loadGeneration
        if isLive { activeLiveURL = url }
        AppLog.info("player", "load \(request.item.id) source=\(request.source.ownId) host=\(url.host ?? "?")")
        if request.item.isChannel {
            IPTVStore.shared.logZap("load", fields: "host=\(url.host ?? "?")")
        }
        // Nouveau load : arrêter l’ancien moniteur (reprise après play()).
        stopTwitchAdMonitor(restoreVolume: true)
        armStartupTimeout()
        loadTask = Task { [weak self] in
            guard let self else { return }
            var loadOptions = options
            do {
                // Anime upscaling, decided before the load so the first frame is already upscaled.
                if self.startupPlan.checkAnime, await self.isAnime() {
                    loadOptions.upscalesLowResolutionVideo = true
                    loadOptions.upscaleScaler = .lineArt
                    AppLog.info("player", "anime upscaling on")
                }
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                if self.request.item.isChannel {
                    IPTVStore.shared.logZap(
                        "engine-load",
                        fields: "host=\(url.host ?? "?") pipeline-pending=1"
                    )
                }
                let start = self.isLive ? nil : self.request.startMs.map { $0 / 1000 }
                try await self.engine.load(url: url, startPosition: start, options: loadOptions,
                                           audioSourceStreamIndex: self.audioStreamIndex)
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                self.committedGeneration = generation
                // Première écriture seulement (sticky) si Match frame rate et/ou dynamic range.
                if self.isLive, self.liveDisplay.rate || self.liveDisplay.range {
                    self.matchLiveDisplay()
                }
                self.engine.play()
                self.preferFrenchAudioIfAvailable()
                self.emitProgress(immediate: false)
                self.progressTimer?.invalidate()
                self.progressTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.emitProgress(immediate: false)
                    }
                }
                self.configureTwitchAdProtectionAfterLoad()
            } catch is CancellationError {
            } catch {
                AppLog.warn("player", "load failed: \(error)")
                self.reloadingQuality = false
                self.startupWatch?.cancel()
                self.startupWatch = nil
                // Ne jamais afficher une URL Xtream complète (user/pass dans le chemin).
                if self.request.item.isChannel {
                    await self.failOrRecoverLive(
                        message: error.localizedDescription,
                        generation: generation
                    )
                } else {
                    self.failure = AppLog.redact(error.localizedDescription)
                }
            }
        }
    }

    private func armStartupTimeout() {
        loadBeganAt = Date().timeIntervalSince1970
        started = false
        startupWatch?.cancel()
        let generation = loadGeneration
        let probe = isLive && request.item.isChannel && IPTVStore.shared.shouldProbeTS(channelId: request.item.id)
        startupWatch = Task { [weak self] in
            if probe {
                try? await Task.sleep(for: .seconds(PlaybackStartup.formatProbeSeconds))
                guard let self, !Task.isCancelled, generation == self.loadGeneration else { return }
                let began = self.loadBeganAt ?? Date().timeIntervalSince1970
                if PlaybackStartup.didTimeOut(
                    loadBeganAt: began,
                    now: Date().timeIntervalSince1970,
                    hasStarted: self.started,
                    hasFailure: self.failure != nil,
                    timeout: PlaybackStartup.formatProbeSeconds
                ) {
                    if let url = await IPTVStore.shared.hlsFallbackURL(
                        channelId: self.request.item.id,
                        failureMessage: nil
                    ) {
                        guard !Task.isCancelled, generation == self.loadGeneration,
                              !self.started, self.failure == nil else {
                            IPTVStore.shared.releaseLiveFormatClaim()
                            return
                        }
                        IPTVStore.shared.commitLiveFormatHLS()
                        self.switchLiveURL(url)
                        return
                    }
                }
            }
            let full = PlaybackStartup.timeoutSeconds
            let rest = max(0, full - (probe ? PlaybackStartup.formatProbeSeconds : 0))
            if rest > 0 {
                try? await Task.sleep(for: .seconds(rest))
            }
            guard let self, !Task.isCancelled, generation == self.loadGeneration else { return }
            let began = self.loadBeganAt ?? Date().timeIntervalSince1970
            if PlaybackStartup.didTimeOut(
                loadBeganAt: began,
                now: Date().timeIntervalSince1970,
                hasStarted: self.started,
                hasFailure: self.failure != nil,
                timeout: full
            ) {
                self.failStartupTimeout()
            }
        }
    }

    /// Timeout 20 s : stop moteur + libération du créneau. Back rappellera `endPlayback()`, no-op.
    private func failStartupTimeout() {
        AppLog.warn("player", "startup timeout \(Int(PlaybackStartup.timeoutSeconds))s")
        // Invalide la génération avant `stop`, pour qu’un `.ended` ne ferme pas l’écran.
        loadGeneration &+= 1
        loadTask?.cancel()
        stallWatch?.cancel()
        stallWatch = nil
        recoveryTask?.cancel()
        engine.stop()
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        if request.item.isChannel {
            // « startup timeout » n’est pas un ban : `classify` → nil, le breaker lecture reste fermé.
            IPTVStore.shared.handleStreamOpenFailure(
                channelId: request.item.id,
                message: "startup timeout"
            )
        }
        failure = L("Playback didn't start in time. Check the stream and try again.")
        waiting = false
    }

    /// Remplace l’URL live sans second créneau. Le `.ended` du `stop` vise la génération abandonnée.
    private func switchLiveURL(_ url: URL) {
        loadGeneration &+= 1
        loadTask?.cancel()
        engine.stop()
        failure = nil
        finished = false
        waiting = true
        started = false
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        beginLoad(url: url, options: options, reportStart: false)
    }

    /// Max connections (ouverture) / reconnexion mid-stream / repli HLS / libération du créneau.
    private func failOrRecoverLive(message: String, generation: UInt64) async {
        guard generation == loadGeneration, !stopped, !Task.isCancelled else { return }
        if recoveryGeneration == generation { return }
        recoveryGeneration = generation
        startupWatch?.cancel()
        startupWatch = nil
        stallWatch?.cancel()
        stallWatch = nil
        guard failure == nil else { return }

        // Session live déjà établie : reconnexion (créneau conservé), y compris après un `switchLiveURL`.
        if livePlaybackEstablished {
            await reconnectLiveAfterCutoff(issue: message, generation: generation)
            return
        }

        // `&&` prend un autoclosure : `await` ne peut pas y figurer.
        let reopened = await IPTVStore.shared.retryAfterMaxConnectionsIfNeeded(
            channelId: request.item.id,
            message: message
        )
        if Task.isCancelled || stopped {
            // `retry` a pu reprendre un créneau après le `endPlayback` de Back.
            if reopened { IPTVStore.shared.endPlayback() }
            return
        }
        if reopened {
            let url = activeLiveURL ?? request.source.path.flatMap(URL.init(string:))
            if let url {
                switchLiveURL(url)
                return
            }
        }
        let fallback = await IPTVStore.shared.hlsFallbackURL(
            channelId: request.item.id,
            failureMessage: message
        )
        if Task.isCancelled || stopped {
            if fallback != nil { IPTVStore.shared.releaseLiveFormatClaim() }
            return
        }
        if let fallback {
            IPTVStore.shared.commitLiveFormatHLS()
            switchLiveURL(fallback)
            return
        }
        guard !Task.isCancelled, !stopped else { return }
        IPTVStore.shared.handleStreamOpenFailure(channelId: request.item.id, message: message)
        failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
    }

    /// Tampon bloqué > 12 s après un `.playing` → même chemin qu’une coupure.
    private func armStallWatchdog() {
        stallWatch?.cancel()
        guard request.item.isChannel, isLive, livePlaybackEstablished, failure == nil else { return }
        let generation = loadGeneration
        stallWatch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, !Task.isCancelled else { return }
            guard generation == self.loadGeneration, self.waiting, self.failure == nil,
                  self.livePlaybackEstablished, !self.stopped else { return }
            self.recoveryTask?.cancel()
            self.recoveryTask = Task { @MainActor in
                await self.failOrRecoverLive(message: "stall watchdog", generation: generation)
            }
        }
    }

    /// Reprise mid-stream : freeze + phase reconnecting, **sans** `endPlayback` tant que `.retry`.
    private func reconnectLiveAfterCutoff(issue: String, generation: UInt64) async {
        finished = false
        captureZapFreezeFrame()

        let ban = IPTVStore.shared.isStreamBanSignal(issue)
        let preference = IPTVStore.shared.liveReconnectPreference

        while generation == loadGeneration, !stopped, !Task.isCancelled, failure == nil {
            let online = NetworkReachability.shared.isOnline
            let stable = liveStableBeganAt.map { Date().timeIntervalSince($0) } ?? 0
            if stable >= LiveReconnectPolicy.stableResetSeconds {
                liveReconnectAttempt = 0
            }
            let nextAttempt = liveReconnectAttempt + 1
            let decision = LiveReconnectPolicy.decide(
                attempt: nextAttempt,
                stableSeconds: stable,
                banSignal: ban,
                networkOnline: online,
                format: preference
            )

            switch decision {
            case .giveUp:
                AppLog.warn(
                    "player",
                    "live reconnect giveUp attempt=\(nextAttempt) format=\(preference.rawValue) issue=\(AppLog.redact(issue))"
                )
                livePlaybackEstablished = false
                liveReconnectAttempt = 0
                liveStableBeganAt = nil
                ZapPhaseModel.shared.set(.idle)
                clearZapFreezeFrame()
                IPTVStore.shared.handleStreamOpenFailure(channelId: request.item.id, message: issue)
                failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                return

            case .retry(let delay, let format):
                let displayAttempt = stable >= LiveReconnectPolicy.stableResetSeconds ? 1 : nextAttempt
                ZapPhaseModel.shared.set(
                    .reconnecting(attempt: displayAttempt, total: LiveReconnectPolicy.maxAttempts)
                )
                AppLog.info(
                    "player",
                    "live reconnect attempt=\(displayAttempt)/\(LiveReconnectPolicy.maxAttempts) after=\(Int(delay))s format=\(format.rawValue) online=\(online ? 1 : 0) issue=\(AppLog.redact(issue))"
                )

                // Hors ligne : attendre le réseau sans consommer l’essai, puis tentative immédiate.
                if !online {
                    await waitUntilNetworkOnline(generation: generation)
                    guard generation == loadGeneration, !stopped, !Task.isCancelled else { return }
                    liveReconnectAttempt = displayAttempt
                    liveStableBeganAt = nil
                    guard await switchLiveURLForReconnect(format: format, generation: generation) else {
                        return
                    }
                    return
                }

                liveReconnectAttempt = displayAttempt
                liveStableBeganAt = nil
                if delay > 0 {
                    try? await Task.sleep(for: .seconds(delay))
                }
                guard generation == loadGeneration, !stopped, !Task.isCancelled else { return }

                // Coupure réseau pendant le backoff → retour en ligne = enchaîner sans nouveau délai.
                if !NetworkReachability.shared.isOnline {
                    await waitUntilNetworkOnline(generation: generation)
                    guard generation == loadGeneration, !stopped, !Task.isCancelled else { return }
                }

                guard await switchLiveURLForReconnect(format: format, generation: generation) else {
                    return
                }
                return
            }
        }
    }

    private func switchLiveURLForReconnect(
        format: LiveReconnectPolicy.Format,
        generation: UInt64
    ) async -> Bool {
        guard let url = await IPTVStore.shared.reconnectPlaybackURL(
            channelId: request.item.id,
            format: format
        ) else {
            AppLog.warn("player", "live reconnect URL missing format=\(format.rawValue)")
            livePlaybackEstablished = false
            liveReconnectAttempt = 0
            ZapPhaseModel.shared.set(.idle)
            clearZapFreezeFrame()
            IPTVStore.shared.handleStreamOpenFailure(
                channelId: request.item.id,
                message: "reconnect url failed"
            )
            failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
            return false
        }
        guard generation == loadGeneration, !stopped, !Task.isCancelled else { return false }
        switchLiveURL(url)
        return true
    }

    private func waitUntilNetworkOnline(generation: UInt64) async {
        while !NetworkReachability.shared.isOnline {
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled || stopped || generation != loadGeneration { return }
        }
    }

    /// Présélectionne l’audio français s’il existe, sinon laisse la piste par défaut du flux.
    func preferFrenchAudioIfAvailable() {
        let french = audioTracks.first { track in
            let code = (track.language ?? "").lowercased()
            return code.hasPrefix("fr") || code == "fre" || code == "fra"
        }
        if let french {
            engine.selectAudioTrack(index: french.id)
        }
    }

    /// Ajoute des sous-titres externes après le démarrage (ne retarde pas la lecture).
    func addStremioSubtitles(_ subs: [StremioKit.StremioSubtitle]) {
        for (index, sub) in subs.enumerated() {
            guard let url = URL(string: sub.url) else { continue }
            let title = [sub.lang, "Stremio"].compactMap { $0 }.joined(separator: " · ")
            let track = ExternalSubtitleTrack(
                url: url,
                name: title.isEmpty ? "Sub \(index + 1)" : title,
                language: sub.lang,
                isForced: false,
                httpHeaders: [:]
            )
            engine.addExternalSubtitleTrack(track)
        }
    }

    /// The segments and the next episode, alongside the load.
    private func loadExtras() async {
        guard !isLive, !request.isTrailer else { return }
        if rules.introDB {
            let duration = self.duration > 0 ? self.duration : nil
            serverSegments = await IntroDB.segments(for: request.item, duration: duration)
            guard !Task.isCancelled else { return }
            combineSegments()
        }
        // From a playlist, its next title plays on, in place of a show's next episode.
        if let next = request.queue.first(where: { $0.playable && $0.locationType != "Virtual" }) {
            nextEpisode = next
            mergeChapters()
            return
        }
        if let resolveNextEpisode {
            nextEpisode = await resolveNextEpisode()
        }
        guard !Task.isCancelled else { return }
        mergeChapters()
    }

    /// Prefetch IntroDB de l’épisode suivant une fois la lecture au-delà de 70 %.
    private func maybePrefetchNextIntro() {
        guard !didPrefetchNextIntro, !isLive, rules.introDB, duration > 0 else { return }
        guard position / duration >= 0.7 else { return }
        didPrefetchNextIntro = true
        IntroDB.prefetchNext(nextEpisode)
    }

    /// Skip autorisé pour le curseur milestone (miroir des gardes chrome, sans prefs UI).
    private var skipCursorAllowed: Bool {
        !isLive
            && !request.item.isTwitchStream
            && !waiting
            && started
            && failure == nil
            && !isScrubbing
    }

    /// Recalcule segment skip + up-next seulement quand le résultat change.
    private func refreshSkipCursor() {
        let at = rawPosition
        let mapped = segments.map { IntroDBSegment(type: $0.type, start: $0.start, end: $0.end) }
        let reclaimed = IntroDBSkipLogic.reclaimConsumed(
            position: at,
            segments: mapped,
            consumed: consumedSegmentIDs
        )
        if reclaimed != consumedSegmentIDs {
            consumedSegmentIDs = reclaimed
        }

        let nextActive: MediaSegment?
        if skipCursorAllowed,
           let hit = IntroDBSkipLogic.visibleSegment(
               position: at,
               segments: mapped,
               consumed: consumedSegmentIDs
           ) {
            nextActive = segments.first { $0.type == hit.type && abs($0.start - hit.start) < 0.01 }
        } else {
            nextActive = nil
        }
        if nextActive?.id != activeSkipSegment?.id {
            activeSkipSegment = nextActive
        }

        let eligible = computeUpNextEligible(at: at)
        if eligible != upNextEligible {
            upNextEligible = eligible
        }
    }

    private func computeUpNextEligible(at position: Double) -> Bool {
        guard started, nextEpisode != nil, duration >= 40, nextPrompt != "off" else { return false }
        let threshold: Double
        if nextPrompt == "credits",
           let credits = segments.first(where: {
               $0.type == "Outro" && IntroDBSkipLogic.endsEpisode(
                   IntroDBSegment(type: $0.type, start: $0.start, end: $0.end),
                   duration: duration
               )
           }) {
            threshold = credits.start
        } else {
            threshold = duration - nextLead
        }
        return position >= threshold
    }

    func consumeSkipSegment(_ id: String) {
        guard consumedSegmentIDs.insert(id).inserted else { return }
        refreshSkipCursor()
    }

    func resetSkipConsumption() {
        consumedSegmentIDs = []
        activeSkipSegment = nil
        upNextEligible = false
        refreshSkipCursor()
    }

    /// Cible scrub courante (nil hors scrub) — lit `scrubState`, pas un `@Published` modèle.
    var scrubTarget: Double? { scrubState.target }

    /// Vignette scrub — hors chrome ; lire via `scrubState`.
    var preview: CGImage? { scrubState.preview }

    var scrubSpeed: Int { scrubState.speed }

    /// The file's chapters where it has them, else the server's (as the web app uses them since v0.15.0).
    private func mergeChapters() {
        if fileChapters.isEmpty {
            chapters = serverChapters
        } else {
            chapters = fileChapters.map { PlayerChapter(id: $0.id, name: $0.name, start: $0.startSeconds, image: nil) }
        }
        combineSegments()
    }

    /// A picture of the video at `seconds`: a frame from the engine where it can make one, else the
    /// server's trickplay thumbnail.
    func picture(at seconds: Double) async -> CGImage? {
        if engine.supportsCacheBackedStills, let frame = await engine.scrubThumbnail(atSeconds: seconds, maxWidth: 480) {
            return frame
        }
        return await trickplayPicture(at: seconds)
    }

    private func trickplayPicture(at seconds: Double) async -> CGImage? { nil }

    /// Priorité IntroDB, fallback chapitres (si activés), dédoublonnage ±5 s.
    private func combineSegments() {
        let named = MediaSegment.named(chapters: chapters.map { (title: $0.name, start: $0.start) }, duration: duration)
        // Re-valide avec la durée connue (détection ms/s) — offset déjà appliqué → 0 ici.
        let durationCap = duration > 0 ? duration : nil
        let intro = IntroDBValidate.normalize(
            serverSegments.map { IntroDBSegment(type: $0.type, start: $0.start, end: $0.end) },
            duration: durationCap,
            offset: 0
        ).segments
        let chapterSegs = named.map { IntroDBSegment(type: $0.type, start: $0.start, end: $0.end) }
        let merged = IntroDBValidate.mergeSources(
            introDB: intro,
            chapters: chapterSegs,
            includeChapters: rules.chapterSkips
        )
        segments = merged.map { MediaSegment(type: $0.type, start: $0.start, end: $0.end) }
        if !didLogChapterFallback, serverSegments.isEmpty, rules.chapterSkips, !named.isEmpty {
            didLogChapterFallback = true
            AppLog.info("introdb", "source=chapters segments=\(segments.count)")
        }
    }

    /// Anime by genres/tags/ids on the item, or ids Stremio kitsu/mal/anilist.
    private func isAnime() async -> Bool {
        guard !isLive else { return false }
        if request.item.hasAnimeIds { return true }
        let sid = request.item.stremioID.lowercased()
        return sid.hasPrefix("kitsu:") || sid.hasPrefix("mal:") || sid.hasPrefix("anilist:")
    }

    private func serverStreams() -> [MediaStream] {
        (request.source.mediaStreams ?? []).filter { stream in
            stream.type == "Subtitle" && stream.isExternal == true
                && stream.deliveryUrl.flatMap({ URL(string: $0) })?.scheme != nil
        }
    }

    private func serverSubtitles() -> [ExternalSubtitleTrack] {
        serverStreams().compactMap { stream in
            guard let address = stream.deliveryUrl, let url = URL(string: address), url.scheme != nil else { return nil }
            return ExternalSubtitleTrack(
                url: url,
                name: stream.displayTitle ?? stream.title,
                language: stream.language,
                isForced: stream.isForced ?? false,
                httpHeaders: [:]
            )
        }
    }

    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
    }

    private func setPaused(_ value: Bool) {
        paused = value
    }

    func togglePause() {
        engine.togglePlayPause()
    }

    /// Pose les critères HDMI pour le live (frame rate / plage). Sticky session : une seule
    /// écriture par entrée lecteur — les zaps suivants ne renégocient plus (pas de logo HDR).
    private func matchLiveDisplay() {
        guard let manager = Self.window?.avDisplayManager, manager.isDisplayCriteriaMatchingEnabled else { return }
        let width = Int32(max(engine.sourceVideoWidth, 16)), height = Int32(max(engine.sourceVideoHeight, 16))
        let hdr = liveDisplay.range && engine.sourceVideoFormat != .sdr
        let screenRate = Float(Self.window?.screen.maximumFramesPerSecond ?? 60)
        let rate = liveDisplay.rate ? Float(engine.sourceVideoFrameRate ?? Double(screenRate)) : screenRate
        let next = DisplayCriteriaSnapshot(frameRate: Double(rate), isHDR: hdr)
        // Sticky dès qu’un mode a déjà été posé pour cette session live.
        let sticky = lastHostDisplayCriteria != nil
        guard DisplayCriteriaPolicy.shouldWrite(
            current: lastHostDisplayCriteria,
            next: next,
            stickySession: sticky
        ) else { return }
        var extensions: [CFString: Any] = [
            kCMFormatDescriptionExtension_ColorPrimaries: hdr ? kCMFormatDescriptionColorPrimaries_ITU_R_2020 : kCMFormatDescriptionColorPrimaries_ITU_R_709_2,
            kCMFormatDescriptionExtension_YCbCrMatrix: hdr ? kCMFormatDescriptionYCbCrMatrix_ITU_R_2020 : kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2,
            kCMFormatDescriptionExtension_TransferFunction: kCMFormatDescriptionTransferFunction_ITU_R_709_2,
        ]
        if hdr {
            extensions[kCMFormatDescriptionExtension_TransferFunction] = engine.sourceVideoFormat == .hlg
                ? kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG : kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ
        }
        var description: CMFormatDescription?
        CMVideoFormatDescriptionCreate(allocator: nil, codecType: hdr ? kCMVideoCodecType_HEVC : kCMVideoCodecType_H264,
                                       width: width, height: height, extensions: extensions as CFDictionary,
                                       formatDescriptionOut: &description)
        guard let description else { return }
        manager.preferredDisplayCriteria = AVDisplayCriteria(refreshRate: rate, formatDescription: description)
        wroteCriteria = true
        lastHostDisplayCriteria = next
    }

    // MARK: Holding left or right

    private var previewBusy = false
    private var previewWanted: Double?
    private var scrubTask: Task<Void, Never>?
    private var scrubDirection = 0
    var scrubbing: Bool { scrubTask != nil || isScrubbing }

    private func updateScrubTarget(_ value: Double?) {
        let previous = scrubState.target
        scrubState.setTarget(value)
        if let value {
            wantPreview(value)
        } else if previous != nil {
            endPreviews()
        }
    }

    /// The scrub is over: its frame goes, and the engine closes the decoders that made the frames,
    /// which on a 4K title cost 100 to 160 MB each.
    private func endPreviews() {
        scrubState.setPreview(nil)
        let engine = engine
        Task { await engine.releaseScrubPreviewDecoders() }
    }

    /// Asks the engine for a frame at `seconds`; while one is being made, only the latest ask waits.
    private func wantPreview(_ seconds: Double) {
        // From the engine where it holds the bytes, else the server's trickplay; else the time alone.
        guard scrubPreviews, engine.supportsCacheBackedStills || trickplay != nil else { return }
        previewWanted = seconds
        guard !previewBusy else { return }
        previewBusy = true
        Task { [weak self] in
            guard let self else { return }
            let image = await self.picture(at: seconds)
            self.previewBusy = false
            guard self.scrubState.target != nil else { return }
            if let image { self.scrubState.setPreview(image) }
            if let wanted = self.previewWanted, wanted != seconds { self.wantPreview(wanted) }
        }
    }

    /// Scrubs while left or right is held, faster the longer it's held: 10x, then 30x after
    /// 1.5 s, 60x after 3 s and 120x from 5 s. Letting go seeks there once.
    /// Asking again in the same direction carries on; the other way turns round from where it got to.
    func startScrub(_ direction: Int) {
        if scrubTask != nil && scrubDirection == direction { return }
        scrubTask?.cancel()
        scrubDirection = direction
        isScrubbing = true
        updateScrubTarget(scrubState.target ?? position)
        let tick = 0.2
        scrubTask = Task { [weak self] in
            var held = 0.0
            while !Task.isCancelled {
                guard let self else { return }
                let rate: Double = held < 1.5 ? 10 : held < 3 ? 30 : held < 5 ? 60 : 120
                self.scrubState.setSpeed(direction * Int(rate))
                let next = (self.scrubState.target ?? self.position) + Double(direction) * rate * tick
                self.updateScrubTarget(min(max(next, 0), max(self.duration - 1, 0)))
                held += tick
                try? await Task.sleep(for: .milliseconds(Int(tick * 1000)))
            }
        }
    }

    func endScrub() {
        scrubTask?.cancel()
        scrubTask = nil
        scrubDirection = 0
        if let target = scrubState.target { seek(to: target) }
        updateScrubTarget(nil)
        scrubState.setSpeed(0)
        isScrubbing = false
    }

    // MARK: Swiping while paused

    private var swipeFrom: Double?

    /// A swipe across the remote while paused: the whole surface is a quarter of the video,
    /// and never less than two minutes, so a few quick swipes cross any of it.
    func startSwipe() {
        isScrubbing = true
        swipeFrom = scrubState.target ?? position
        updateScrubTarget(swipeFrom)
    }

    func swipe(_ share: Double) {
        guard let swipeFrom else { return }
        let span = max(duration / 4, 120)
        updateScrubTarget(min(max(swipeFrom + share * span, 0), max(duration - 1, 0)))
    }

    /// Lifting the finger seeks there once; playback stays paused.
    func endSwipe() {
        swipeFrom = nil
        if let target = scrubState.target { seek(to: target) }
        updateScrubTarget(nil)
        isScrubbing = false
    }

    func seek(to seconds: Double) {
        let target = min(max(seconds, 0), max(duration - 1, 0))
        rawPosition = target
        clock.setPosition(target, force: true)
        refreshSkipCursor()
        Task { await engine.seek(to: target) }
    }

    func setSpeed(_ value: Double) {
        speed = value
        engine.setRate(Float(heldRate ?? value))
    }

    /// Held speed: faster while Select is held on the video, back to the speed set once it's let go.
    @Published private(set) var heldRate: Double?

    func hold(_ rate: Double?) {
        heldRate = rate
        engine.setRate(Float(rate ?? speed))
    }

    /// Seek bar previews: frames of where a scrub would land, which cost a little data each.
    var scrubPreviews = true

    // MARK: Subtitle lift

    /// The user's subtitle style, which the lift raises from.
    private var baseLook = SubtitleLook()
    /// The share of the screen the subtitles are kept above now.
    private var lift: Double = 0
    private var liftTask: Task<Void, Never>?

    /// Keeps the subtitles above `share` of the screen's height, which the controls cover, or back
    /// to their own height at 0, sliding over the web app's 300 ms (SUBTITLE_LIFT_MS).
    func liftSubtitles(_ share: Double) {
        let target = min(max(share, 0), 0.9)
        guard abs(target - lift) > 0.001 else { return }
        liftTask?.cancel()
        let from = lift
        let start = Date()
        liftTask = Task { [weak self] in
            while !Task.isCancelled {
                let done = min(1, Date().timeIntervalSince(start) / 0.3)
                // The web app's ease, 1 - (1 - t)^3.
                let value = from + (target - from) * (1 - pow(1 - done, 3))
                self?.applyLift(value)
                if done >= 1 { return }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func applyLift(_ value: Double) {
        lift = value
        var look = baseLook
        // Percent from the top where the bottom line sits: the higher of the user's own and the controls'.
        look.position = min(baseLook.position, 100 - value * 100)
        overlay.look = look
    }

    func setFit(_ value: Fit) {
        fit = value
        engine.videoGravity = value.gravity
        overlay.gravity = value.gravity
    }

    func skip(_ seconds: Double) {
        seek(to: position + seconds)
    }

    func selectAudio(_ id: Int) {
        engine.selectAudioTrack(index: id)
        // Kept for the show's other episodes; picking what the settings would play forgets it.
        if remember.audio, let language = LanguageCodes.normal(audioTracks.first(where: { $0.id == id })?.language) {
            let usual = LanguageCodes.normal(LanguageCodes.first(baseTracks.audioLanguages, in: audioTracks, language: \.language)?.first?.language)
            ShowPicks.shared.save(for: request.item, audio: .some(language == usual ? nil : language), subtitle: nil)
        }
    }

    /// A track named by the server's stream index, as a remote names it: the file's own streams by
    /// their index, the server's subtitle files by their place among them; below zero, no subtitles.
    func selectServerTrack(audio: Bool, index: Int) {
        if audio {
            if audioTracks.contains(where: { $0.id == index }) { selectAudio(index) }
            return
        }
        guard index >= 0 else { return selectSubtitle(nil) }
        let streams = request.source.mediaStreams ?? []
        if let stream = streams.first(where: { $0.index == index }), stream.isExternal == true {
            if let at = serverStreams().firstIndex(of: stream) { selectSubtitle(AetherEngine.externalSubtitleTrackIDBase + at) }
        } else if subtitleTracks.contains(where: { $0.id == index }) {
            selectSubtitle(index)
        }
    }

    func selectSubtitle(_ id: Int?) {
        if let id { engine.selectSubtitleTrack(index: id) } else { engine.clearSubtitle() }
        if remember.subtitles {
            let track = id.flatMap { id in subtitleTracks.first { $0.id == id } }
            let pick: String?
            if let track {
                let language = LanguageCodes.normal(track.language) ?? ""
                let kind = SubtitleKind.of(title: track.name, forced: track.isForced, hearingImpaired: track.isHearingImpaired)
                pick = kind.map { $0 == .normal ? language : "\(language):\($0.rawValue)" } ?? language
            } else {
                pick = "off"
            }
            // Picking what the settings would show forgets the pick.
            let usual = LanguageCodes.first(baseTracks.subtitleLanguages, in: subtitleTracks, language: \.language)?.first
            let wouldShow = !["None", "OnlyForced"].contains(baseTracks.subtitleMode)
            let same = track.map { $0.id == usual?.id && wouldShow } ?? !wouldShow
            ShowPicks.shared.save(for: request.item, audio: nil, subtitle: .some(same ? nil : pick))
        }
    }

    private func emitProgress(immediate: Bool) {
        guard !request.isTrailer, !isLive else { return }
        onProgress?(position, duration, immediate)
    }

    /// Arrête la lecture et libère l’engine. Idempotent (pas de double `endPlayback`).
    /// Après un timeout live, le créneau est déjà rendu : ce `endPlayback` est un no-op.
    /// Remet `preferredDisplayCriteria` à `nil` uniquement ici (sortie lecteur), pas entre chaînes.
    func stop() {
        guard !stopped else { return }
        stopped = true
        switchingLiveChannel = false
        // Avant `endPlayback` : sleep reconnexion / max-connections ne doit pas rouvrir après Back.
        recoveryTask?.cancel()
        loadTask?.cancel()
        startupWatch?.cancel()
        stallWatch?.cancel()
        stallWatch = nil
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        // Une seule libération de créneau (y compris si une reconnexion était en cours).
        if isLive { IPTVStore.shared.endPlayback() }
        if wroteCriteria {
            Self.window?.avDisplayManager.preferredDisplayCriteria = nil
            wroteCriteria = false
            lastHostDisplayCriteria = nil
        }
        clearZapFreezeFrame()
        progressTimer?.invalidate()
        extrasTask?.cancel()
        stopTwitchAdMonitor(restoreVolume: true)
        IntroDB.cancelInFlight()
        emitProgress(immediate: true)
        bag.removeAll()
        overlay.clear()
        engine.stop(resetDisplayCriteria: true, finalTeardown: true)
    }

    // MARK: Twitch ad protection (VOD-delay / Usher monitor)

    private func isPlayablePlaybackURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "http" || scheme == "https" { return true }
        // Master synthétique VOD-delay (variantes HTTPS).
        return scheme == "file" && request.item.isTwitchStream && request.twitchVodDelaySeconds != nil
    }

    private func configureTwitchAdProtectionAfterLoad() {
        if let delay = request.twitchVodDelaySeconds, delay > 0 {
            stopTwitchAdMonitor(restoreVolume: true)
            didSeekTwitchVodDelay = false
            adBlock.setDelayMode(enabled: true, seconds: Int(delay.rounded()))
            seekTwitchVodDelayIfNeeded(duration: duration)
            return
        }
        adBlock.setDelayMode(enabled: false)
        startTwitchAdMonitorIfNeeded()
    }

    private func seekTwitchVodDelayIfNeeded(duration: Double) {
        guard let delay = request.twitchVodDelaySeconds, delay > 0, !didSeekTwitchVodDelay, !stopped else { return }
        guard duration >= TwitchLiveVodResolver.minimumVodDurationSeconds else { return }
        let target = max(0, duration - delay)
        didSeekTwitchVodDelay = true
        AppLog.info("player", "twitch vod-delay seek target=\(Int(target))s delay=\(Int(delay))s")
        seek(to: target)
    }

    private func startTwitchAdMonitorIfNeeded() {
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

    private func stopTwitchAdMonitor(restoreVolume: Bool) {
        adMonitorTask?.cancel()
        adMonitorTask = nil
        adBlock.clear()
        didSeekTwitchVodDelay = false
        if restoreVolume, let volume = volumeBeforeAd {
            engine.volume = volume
            volumeBeforeAd = nil
        }
    }

    private func applyTwitchAdProbe(_ result: TwitchAdProbeResult) {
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

    /// Relance un titre VOD après erreur / timeout.
    func retryPlayback() {
        guard !stopped, !isLive else { return }
        guard let url = request.source.path.flatMap(URL.init(string:)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            failure = L("This version has no address to play.")
            return
        }
        failure = nil
        finished = false
        waiting = true
        loadTask?.cancel()
        beginLoad(url: url, options: makeLoadOptions(), reportStart: true)
    }

    /// Relance le même flux live après une erreur (sans recreer le modèle).
    /// Le timeout a déjà libéré le créneau : `reopenPlayback` en reprend un, sans second `close`.
    func retryLiveLoad() {
        guard isLive, !stopped else { return }
        let url = activeLiveURL ?? request.source.path.flatMap(URL.init(string:))
        guard let url,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            failure = L("This channel didn't play.")
            return
        }
        failure = nil
        finished = false
        waiting = true
        started = false
        recoveryGeneration = nil
        livePlaybackEstablished = false
        liveReconnectAttempt = 0
        liveStableBeganAt = nil
        stallWatch?.cancel()
        stallWatch = nil
        // Abandonne la génération courante avant `stop` : le `.ended` ne ferme pas l’écran.
        loadGeneration &+= 1
        loadTask?.cancel()
        startupWatch?.cancel()
        startupWatch = nil
        recoveryTask?.cancel()
        engine.stop()
        let options = liveLoadOptions ?? makeLoadOptions()
        liveLoadOptions = options
        loadTask = Task { [weak self] in
            guard let self else { return }
            let ok = await IPTVStore.shared.reopenPlayback(channelId: self.request.item.id)
            guard !Task.isCancelled else { return }
            guard ok else {
                self.failure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                return
            }
            // `beginLoad` remplace `loadTask` par la tâche de chargement moteur.
            self.beginLoad(url: url, options: options, reportStart: false)
        }
    }
}

/// The engine's picture with the subtitles over it.
struct VideoSurface: UIViewRepresentable {
    let model: PlayerModel
    /// Passé explicitement pour forcer `updateUIView` quand le freeze change.
    var freezeImage: UIImage?

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        let video = AetherPlayerView()
        video.tag = 1001
        let freeze = UIImageView()
        freeze.tag = 1002
        freeze.contentMode = .scaleAspectFit
        freeze.isHidden = true
        freeze.isUserInteractionEnabled = false
        for view in [video, freeze, model.overlay] as [UIView] {
            view.frame = container.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.addSubview(view)
        }
        model.boundVideoView = video
        model.engine.bind(view: video)
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let freeze = uiView.viewWithTag(1002) as? UIImageView else { return }
        if let image = freezeImage {
            freeze.image = image
            freeze.isHidden = false
        } else {
            freeze.image = nil
            freeze.isHidden = true
        }
    }
}


/// A chapter as the player lists it: from the file, or from the server with its picture.
struct PlayerChapter: Identifiable, Hashable {
    let id: Int
    let name: String
    let start: Double
    let image: URL?
}
