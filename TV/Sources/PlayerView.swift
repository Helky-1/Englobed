import AetherEngineFeatures
import AVKit
import Combine
import Observation
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
import YouTubeKit
import YouTubeMusicKit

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
@Observable
@MainActor
final class PlayerClock {
    var position: Double = 0
    var duration: Double = 0
    var buffered: Double = 0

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

/// Scrub / preview isolés — ticks 200 ms et `CGImage` hors de l'Observation de `PlayerModel`.
@Observable
@MainActor
final class PlayerScrubState {
    var target: Double?
    var preview: CGImage?
    var speed = 0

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
/// AetherEngine 7.85.0 : `LoadOptions` live = `isLive`, `dvrWindowSeconds`, `liveJoinProfile`,
/// `liveEdgeCushionSeconds`, `nativeRemoteHLS`, `httpHeaders`, `displayCriteriaOwner`, désentrelacement.
/// `stop(resetDisplayCriteria:finalTeardown:)` → `.idle`, ferme session/réseau ; `false` garde HDMI.
/// `load` appelle `stopInternal` avant la nouvelle source. Après `stop`/`load` : buffering/1ʳᵉ image à false.
/// Pipeline : `$videoRoute` (remoteBypass/loopback/software). Live-only (`dvrWindowSeconds=nil`) = fenêtre
/// glissante avec éviction (pas de soft-reload app). Pas d’API d’éviction live séparée hors ces options.
@Observable
@MainActor
final class PlayerModel {
    /// Progression / durée / buffer — observer `clock`, pas le modèle entier.
    @ObservationIgnored
    let clock = PlayerClock()
    /// Cible scrub + vignette — observer `scrubState` pendant un scrub uniquement.
    @ObservationIgnored
    let scrubState = PlayerScrubState()
    @ObservationIgnored
    let liveState = PlayerLiveState()

    var paused = false
    /// The title has played: until then the shared engine can still hold the last one's length
    /// and position, which the next episode's offer mustn't read.
    var started = false {
        didSet { if started != oldValue { refreshSkipCursor() } }
    }
    var waiting = true {
        didSet { if waiting != oldValue { refreshSkipCursor() } }
    }
    /// Lecture seule via `clock` — hors Observation du modèle (pas de rebuild chrome à chaque tick).
    var position: Double {
        get { clock.position }
        set { clock.setPosition(newValue, force: true) }
    }
    var duration: Double {
        get { clock.duration }
        set { clock.setDuration(newValue) }
    }
    var audioTracks: [TrackInfo] = []
    var subtitleTracks: [TrackInfo] = []
    var activeAudio: Int?
    var activeSubtitle: Int?
    /// Paroles du titre musical (LrcLib), chargées par `loadLyrics()` — alimente
    /// le panneau « Paroles » du chrome. Vide hors YouTube Music ou sans paroles.
    var lyrics: [LyricLine] = []
    var isLoadingLyrics = false
    var lyricsOffset: TimeInterval = 0
    var unadjustedLyrics: MusicLyrics?
    /// Client LrcLib partagé (session HTTP réutilisée).
    static let lyricsClient = LrcLibClient(cache: .shared)
    static let sponsorBlockClient = SponsorBlockClient()
    var failure: String? {
        didSet { if failure != oldValue { refreshSkipCursor() } }
    }
    var finished = false
    /// The file's chapters, or the server's where the file has none, with pictures where there are.
    var chapters: [PlayerChapter] = []
    @ObservationIgnored
    var fileChapters: [ChapterInfo] = []
    @ObservationIgnored
    var serverChapters: [PlayerChapter] = []
    /// The server's trickplay sheet for this version, and the sheets fetched so far.
    @ObservationIgnored
    var trickplay: (sheet: TrickplaySheet, width: Int)?
    @ObservationIgnored
    var sheets: [Int: CGImage] = [:]
    /// How far ahead of the start the stream is held, in seconds.
    var buffered: Double {
        get { clock.buffered }
        set { clock.setBuffered(newValue, minDelta: 0) }
    }
    var speed: Double = 1
    var musicPlaybackRate: Double
    var youTubePreferences: YouTubeLocalPlaybackPreferences
    var youTubeAudioSelectionAvailable = false
    var youTubeAudioTrackFallbackMessage: String?
    var youTubeSubtitleTrackFallbackMessage: String?
    var fit: Fit = .fit
    /// Intros, recaps et génériques : chapitres fichier et/ou IntroDB.
    var segments: [MediaSegment] = [] {
        didSet { refreshSkipCursor() }
    }
    /// Segment skip visible (milestone) — change seulement à l’entrée / sortie de zone.
    var activeSkipSegment: MediaSegment?
    /// Seuil « up next » atteint — booléen stable, pas un tick d’horloge.
    var upNextEligible = false
    /// Scrub en cours (début/fin seulement) — la chrome s’en sert sans suivre chaque `target`.
    var isScrubbing = false {
        didSet { if isScrubbing != oldValue { refreshSkipCursor() } }
    }
    /// The episode after this one, which the up next offer plays.
    var nextEpisode: Item? {
        didSet { refreshSkipCursor() }
    }
    var youTubeUpNext: [Item] = []
    var sponsorBlockSkipNoticeID: UUID?
    /// What the pause screen says about the title, read where the item came without it.
    var overview: String?
    /// Seconds the subtitles are shown later (negative: earlier) than the file says.
    var subtitleDelay: Double = 0
    /// Seconds the sound is held back (negative: brought forward) against the picture.
    var audioDelay: Double = 0
    /// Qualités HLS Twitch (Auto + ladder), quand le live en expose.
    var twitchQualities: [TwitchStreamQuality] = []
    var selectedTwitchQualityID: String = TwitchStreamQuality.auto.id
    /// Anti-pub Twitch (Usher) — observer `adBlock`, pas le modèle entier.
    @ObservationIgnored
    let adBlock = TwitchAdBlockState()
    /// Segments skip déjà passés / sautés / timeout — gérés ici pour reclaim O(1) hors chrome.
    @ObservationIgnored
    var consumedSegmentIDs: Set<String> = []
    /// Temps moteur brut (chaque tick) — le seuil UI de `clock` peut ignorer les micro-deltas.
    @ObservationIgnored
    var rawPosition: Double = 0
    /// Offre up-next : `"off"` | `"credits"` | lead avant la fin.
    @ObservationIgnored
    let nextPrompt: String
    @ObservationIgnored
    let nextLead: Double
    @ObservationIgnored
    let musicLyricsEnabled: Bool
    @ObservationIgnored
    let musicAutoplayEnabled: Bool
    @ObservationIgnored
    let youTubeLiveCaptionsEnabled: Bool
    @ObservationIgnored
    let youTubeCaptionLanguage: String?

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

    @ObservationIgnored
    let engine: AetherEngine
    @ObservationIgnored
    let overlay: SubtitleOverlayView
    /// Remplacé au zap doux (`switchLiveChannel`) sans recreer le modèle ni la `VideoSurface`.
    var request: PlayRequest
    /// A channel or another source with no end: played at its live edge, with no seeking.
    @ObservationIgnored
    let isLive: Bool
    @ObservationIgnored
    var bag = Set<AnyCancellable>()
    @ObservationIgnored
    var loadTask: Task<Void, Never>?
    @ObservationIgnored
    var startupWatch: Task<Void, Never>?
    /// Ticks de progression (2 s), annulés avec la génération de load.
    @ObservationIgnored
    var progressTask: Task<Void, Never>?
    /// Sync bibliothèque : une seule tâche, la précédente est annulée.
    @ObservationIgnored
    var progressSyncTask: Task<Void, Never>?
    @ObservationIgnored
    var stopped = false
    @ObservationIgnored
    var loadBeganAt: TimeInterval?
    /// Incrémenté à chaque `beginLoad`. Un `.ended` / `.error` d’une génération antérieure est ignoré.
    @ObservationIgnored
    var loadGeneration: UInt64 = 0
    /// Génération dont le `load` a abouti : seule elle accepte un état terminal.
    @ObservationIgnored
    var committedGeneration: UInt64 = 0
    /// Premier événement de `engine.$state` : valeur rejouée à l’abonnement (flux précédent).
    @ObservationIgnored
    var ignoreInitialState = true
    @ObservationIgnored
    var ignoreInitialPlaybackPhase = true
    @ObservationIgnored
    var lastPlaybackPhase: PlaybackPhase?
    /// Dernière génération déjà prise en charge par `failOrRecoverLive` (évite sink + catch).
    @ObservationIgnored
    var recoveryGeneration: UInt64?
    /// Reprise max-connections / repli HLS / reconnexion live lancée hors de `loadTask`.
    @ObservationIgnored
    var recoveryTask: Task<Void, Never>?
    /// Watchdog tampon bloqué, armé selon `LivePlaybackPolicy`.
    @ObservationIgnored
    var stallWatch: Task<Void, Never>?
    @ObservationIgnored
    var didLogFirstFrame = false
    /// Dernière URL live réellement chargée (repli HLS compris), pour « Réessayer ».
    @ObservationIgnored
    var activeLiveURL: URL?
    /// Chaîne live déjà démarrée au moins une fois dans cette session lecteur.
    @ObservationIgnored
    var livePlaybackEstablished = false
    /// Compteur de reprises mid-stream (remis à zéro après 30 s stables via la politique).
    @ObservationIgnored
    var liveReconnectAttempt = 0
    /// Début de la plage de lecture stable (après `.playing` sans coupure).
    @ObservationIgnored
    var liveStableBeganAt: Date?
    @ObservationIgnored
    var onPlaybackStart: (() -> Void)?
    @ObservationIgnored
    var onFinished: (() -> Void)?
    /// Stremio library sync: position/duration in seconds, `immediate` skips debounce.
    @ObservationIgnored
    var onProgress: ((Double, Double, Bool) -> Void)?
    /// Next episode via meta Stremio.
    @ObservationIgnored
    var resolveNextEpisode: (() async -> Item?)?

    /// The account's track rules with the show's pick, and whether a pick here is remembered.
    @ObservationIgnored
    let tracks: TrackRules
    @ObservationIgnored
    let baseTracks: TrackRules
    @ObservationIgnored
    let remember: (audio: Bool, subtitles: Bool)
    @ObservationIgnored
    let audioShaping: AudioShaping
    @ObservationIgnored
    let defaultAudioDelay: Double
    /// Live TV's display matching: whether a channel switches the TV's frame rate, and its range.
    @ObservationIgnored
    let liveDisplay: (rate: Bool, range: Bool)
    /// Display criteria this player wrote itself, which it clears as it stops.
    @ObservationIgnored
    var wroteCriteria = false
    /// Derniers critères écrits par l’hôte (évite une renégociation HDMI inutile au zap).
    @ObservationIgnored
    var lastHostDisplayCriteria: DisplayCriteriaSnapshot?
    /// Dernière image capturée avant `engine.stop` au zap — masque le trou noir jusqu’à la 1ʳᵉ frame.
    var zapFreezeImage: UIImage?
    /// Vue vidéo liée par `VideoSurface` (snapshot freeze).
    @ObservationIgnored
    weak var boundVideoView: UIView?
    @ObservationIgnored
    var isCapturingZapFreeze = false
    @ObservationIgnored
    var zapFreezeCaptureID: UInt64 = 0
    /// The audio stream picked before the load, where the server describes the streams.
    @ObservationIgnored
    var audioStreamIndex: Int32?
    @ObservationIgnored
    let speakers: SpatialSpeakerLayout?
    @ObservationIgnored
    let animeUpscaling: Bool
    var animeUpscalingOverride: Bool?
    @ObservationIgnored
    let deinterlaceDecomb: Bool
    @ObservationIgnored
    let rules: PlayerRules
    /// Plan de démarrage (ShowPicks / Stremio / anime) — tout faux pour une chaîne IPTV.
    @ObservationIgnored
    var startupPlan: LiveStartupPlan
    /// User-Agent IPTV optionnel (`iptv.userAgent`, vide = défaut moteur).
    @ObservationIgnored
    var iptvUserAgent: String
    /// Segments IntroDB (ou legacy serveur), avant fusion avec les chapitres du fichier.
    @ObservationIgnored
    var serverSegments: [MediaSegment] = []
    @ObservationIgnored
    let sponsorBlockEnabled: Bool
    @ObservationIgnored
    var sponsorBlockSegments: [SponsorBlockSegment] = []
    @ObservationIgnored
    var consumedSponsorBlockSegmentIDs: Set<String> = []
    @ObservationIgnored
    var sponsorBlockTask: Task<Void, Never>?
    @ObservationIgnored
    var twitchMasterURL: URL?
    /// Options du dernier load live, réutilisées pour un changement de qualité.
    @ObservationIgnored
    var liveLoadOptions: LoadOptions?
    @ObservationIgnored
    var nativeHLSFallbackActive = false
    /// Ignore un `.ended` transitoire pendant un reload de qualité Twitch.
    @ObservationIgnored
    var reloadingQuality = false
    /// Prefetch IntroDB de l’épisode suivant (une fois au-delà de 70 %).
    @ObservationIgnored
    var didPrefetchNextIntro = false
    @ObservationIgnored
    var didLogChapterFallback = false
    @ObservationIgnored
    var extrasTask: Task<Void, Never>?
    @ObservationIgnored
    var adMonitorTask: Task<Void, Never>?
    @ObservationIgnored
    var youtubeLiveCaptionTask: Task<Void, Never>?
    @ObservationIgnored
    var youtubeEngineFailedClientNames: [String] = []
    @ObservationIgnored
    var youtubeLiveCaptionRegistrations: [Int: YouTubeLiveCaptionRegistration] = [:]
    @ObservationIgnored
    var youtubeLiveCaptionDirectoryURL: URL?
    @ObservationIgnored
    var lastYouTubeAudioRestoreKey: String?
    @ObservationIgnored
    var lastYouTubeSubtitleRestoreKey: String?
    @ObservationIgnored
    var volumeBeforeAd: Float?
    @ObservationIgnored
    var twitchAdMonitorURL: URL?
    @ObservationIgnored
    var didSeekTwitchVodDelay = false
    /// Zap doux en cours : ignore un `.ended` / reset HDMI entre deux chaînes.
    @ObservationIgnored
    var switchingLiveChannel = false

    init(request: PlayRequest, engine: AetherEngine, tracks: TrackRules = TrackRules(),
         baseTracks: TrackRules = TrackRules(),
         remember: (audio: Bool, subtitles: Bool) = (true, true), audioShaping: AudioShaping = AudioShaping(),
         audioDelay: Double = 0,
         liveDisplay: (rate: Bool, range: Bool) = (true, true),
         look: SubtitleLook = SubtitleLook(), speakers: SpatialSpeakerLayout? = .l714, animeUpscaling: Bool = false,
         animeUpscalingOverride: Bool? = nil, deinterlaceDecomb: Bool = false, rules: PlayerRules = PlayerRules(),
         nextPrompt: String = "off", nextLead: Double = 30,
         musicLyricsEnabled: Bool = true,
         musicAutoplayEnabled: Bool = false,
         sponsorBlockEnabled: Bool = false,
         musicPlaybackRate: Double = 1,
         youTubeLiveCaptionsEnabled: Bool = true,
         youTubeCaptionLanguage: String? = nil,
         youTubePreferences: YouTubeLocalPlaybackPreferences = YouTubeLocalPlaybackPreferences(),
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
        self.animeUpscalingOverride = animeUpscalingOverride
        self.deinterlaceDecomb = deinterlaceDecomb
        self.rules = rules
        self.nextPrompt = nextPrompt
        self.nextLead = nextLead
        self.musicLyricsEnabled = musicLyricsEnabled
        self.musicAutoplayEnabled = musicAutoplayEnabled
        self.sponsorBlockEnabled = sponsorBlockEnabled
        self.musicPlaybackRate = YouTubeLocalSettings.supportedMusicPlaybackRates.contains(musicPlaybackRate) ? musicPlaybackRate : 1
        self.youTubeLiveCaptionsEnabled = youTubeLiveCaptionsEnabled
        self.youTubeCaptionLanguage = youTubeCaptionLanguage
        self.youTubePreferences = youTubePreferences
        self.startupPlan = startupPlan ?? LiveStartupPlan.make(
            isChannel: request.item.isChannel,
            isTrailer: request.isTrailer,
            hasStremioAuth: false,
            isYouTubeVideo: request.isYouTubePlayback
        )
        self.iptvUserAgent = iptvUserAgent
        overlay = SubtitleOverlayView()
        overlay.look = look
        baseLook = look
        twitchQualities = request.twitchQualities
        selectedTwitchQualityID = request.twitchQualityID ?? TwitchStreamQuality.auto.id
        twitchMasterURL = request.twitchMasterURL
        twitchAdMonitorURL = request.twitchAdMonitorURL
        if request.isMusicPlayback, !isLive {
            speed = musicPlaybackRate
        } else if request.isYouTubePlayback, !request.isTrailer, !isLive {
            speed = youTubePreferences.playbackRate
        }
        observe()
    }

    // Scrub / swipe / subtitle lift (stockés ici : pas d'extension avec stored props).
    @ObservationIgnored
    var previewBusy = false
    @ObservationIgnored
    var previewWanted: Double?
    @ObservationIgnored
    var scrubTask: Task<Void, Never>?
    @ObservationIgnored
    var scrubDirection = 0
    @ObservationIgnored
    var swipeFrom: Double?
    var heldRate: Double?
    @ObservationIgnored
    var scrubPreviews = true
    @ObservationIgnored
    var baseLook = SubtitleLook()
    @ObservationIgnored
    var lift: Double = 0
    @ObservationIgnored
    var liftTask: Task<Void, Never>?
    /// Zap doux applicable : modèle live IPTV encore actif (pas après `stop()` final).
    var canSwitchLiveChannel: Bool {
        !stopped && request.item.isChannel && isLive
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
