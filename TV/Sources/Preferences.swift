import AetherEngineFeatures
import EnglobeDCore
import Observation
import SwiftUI
import YouTubeMusicKit

// Préférences locales EnglobeD (Stremio / IPTV / Twitch), UserDefaults.

@Observable
@MainActor
final class Preferences {
    /// Réglages synchronisables (clés texte).
    private(set) var custom: [String: String] = [:]
    /// Configuration lecteur (langues audio/sous-titres, etc.).
    private(set) var configuration: [String: Any] = [:]
    private(set) var loaded = false

    @ObservationIgnored private var pushTask: Task<Void, Never>?
    private static let localCustomKey = PrefKey.englobedPrefsCustom.rawValue
    private static let localConfigKey = PrefKey.englobedPrefsConfiguration.rawValue

    /// Charge depuis le disque local (Stremio / IPTV / Twitch).
    func loadLocal() {
        if let saved = Preferences.dictionary(.englobedPrefsCustom) as? [String: String] {
            custom = saved
        }
        if let data = Preferences.data(.englobedPrefsConfiguration),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            configuration = json
        }
        // Intro : plus d’auto-skip — une ancienne valeur « skip » redevient le défaut « ask ».
        if custom["segmentIntro"] == "skip" {
            custom.removeValue(forKey: "segmentIntro")
            Preferences.set(custom, for: .englobedPrefsCustom)
        }
        Theme.apply(accent: accentColor, background: backgroundColor)
        AppLanguage.apply(text("language", "fr"))
        loaded = true
    }

    // MARK: Synced settings

    func text(_ key: String, _ fallback: String) -> String { custom[key] ?? fallback }
    func flag(_ key: String, _ fallback: Bool) -> Bool { custom[key].map { $0 == "1" } ?? fallback }
    func number(_ key: String, _ fallback: Double) -> Double { custom[key].flatMap(Double.init) ?? fallback }

    /// Saves a synced setting; the default is stored as nothing, as the web app stores it.
    func set(_ key: String, _ value: String?, fallback: String) {
        if let value, value != fallback { custom[key] = value } else { custom.removeValue(forKey: key) }
        if key == "accentColor" || key == "backgroundColor" { Theme.apply(accent: accentColor, background: backgroundColor) }
        if key == "language" { AppLanguage.apply(text("language", "auto")) }
        // Settles before it saves, as a run of presses would otherwise send each.
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.push()
        }
    }

    private func push() async {
        Preferences.set(custom, for: .englobedPrefsCustom)
    }

    // MARK: Configuration locale

    func configured<T>(_ key: String) -> T? { configuration[key] as? T }

    func configure(_ changes: [String: Any]) {
        configuration.merge(changes) { _, new in new }
        if let data = try? JSONSerialization.data(withJSONObject: configuration) {
            Preferences.set(data, for: .englobedPrefsConfiguration)
        }
    }

    /// The languages tried in order: the list, else the single preference.
    func languages(list: String, one: String) -> [String] {
        let all = (configuration[list] as? [String]) ?? []
        if !all.isEmpty { return all }
        return (configuration[one] as? String).map { [$0] } ?? []
    }

    // MARK: What the player uses

    var audioLanguages: [String] {
        languages(list: "AudioLanguages", one: "AudioLanguagePreference").filter { $0 != "OriginalLanguage" }
    }

    var subtitleMode: String { configuration["SubtitleMode"] as? String ?? "Default" }

    /// Subtitles in these languages start on their own, unless the mode keeps them off.
    var subtitleLanguages: [String] {
        guard ["Default", "Always", "Smart"].contains(subtitleMode) else { return [] }
        return languages(list: "SubtitleLanguages", one: "SubtitleLanguagePreference")
    }

    // MARK: Track choice, in the user's configuration as the web app keeps it

    /// The type rankings, where the server keeps them (nil where it doesn't, as the web app hides them then).
    var audioTypes: [AudioKind]? {
        (configuration["AudioTypes"] as? [String]).map { saved in
            let ranked = saved.compactMap(AudioKind.init(rawValue:))
            return ranked + AudioKind.allCases.filter { !ranked.contains($0) }
        }
    }

    var subtitleTypes: [SubtitleKind]? {
        (configuration["SubtitleTypes"] as? [String]).map { saved in
            let ranked = saved.compactMap(SubtitleKind.init(rawValue:))
            return ranked + SubtitleKind.allCases.filter { !ranked.contains($0) }
        }
    }

    var rememberAudio: Bool { configuration["RememberAudioSelections"] as? Bool ?? true }
    var rememberSubtitles: Bool { configuration["RememberSubtitleSelections"] as? Bool ?? true }
    /// The player's subtitle list shows only the user's languages, where the server has the setting.
    var listOnlyMyLanguages: Bool? { configuration["ListPreferredSubtitlesOnly"] as? Bool }

    /// The account's track rules, before a show's pick.
    func trackRules(audioLanguages: [String]? = nil) -> TrackRules {
        TrackRules(
            audioLanguages: audioLanguages ?? self.audioLanguages,
            subtitleLanguages: languages(list: "SubtitleLanguages", one: "SubtitleLanguagePreference"),
            subtitleMode: subtitleMode,
            audioTypes: audioTypes ?? AudioKind.allCases,
            subtitleTypes: subtitleTypes ?? SubtitleKind.allCases,
            playDefaultAudio: configuration["PlayDefaultAudioTrack"] as? Bool ?? true
        )
    }

    // MARK: Sound, kept on this Apple TV (the web app's device settings)

    /// `auto`, `stereo`, `5.1` or `7.1`: what the speakers or receiver take.
    var audioChannels: String = Preferences.string(.audioChannels) ?? "auto" {
        didSet { Preferences.set(audioChannels, for: .audioChannels) }
    }
    /// Raises the centre channel by this many dB: 0, 3, 6, 9 or 12.
    var dialogueBoost: Int = Preferences.integer(.dialogueBoost) {
        didSet { Preferences.set(dialogueBoost, for: .dialogueBoost) }
    }
    var nightMode: Bool = Preferences.bool(.nightMode) {
        didSet { Preferences.set(nightMode, for: .nightMode) }
    }
    /// How fast playback runs while Select is held on the video: 1.5, 2 or 3.
    var holdRate: Double = Preferences.object(.holdRate) as? Double ?? 2 {
        didSet { Preferences.set(holdRate, for: .holdRate) }
    }
    var seekPreviews: Bool = Preferences.object(.seekPreviews) as? Bool ?? true {
        didSet { Preferences.set(seekPreviews, for: .seekPreviews) }
    }

    /// The TV's navigation: `rail`, the docked rail down the side, or `top`, tabs across the top,
    /// as the web app's TV navigation setting offers (kept on this Apple TV).
    var tvNavigation: String = Preferences.string(.tvNavigation) ?? "rail" {
        didSet {
            Preferences.set(tvNavigation, for: .tvNavigation)
            Theme.refreshNavigationInsets()
        }
    }

    /// Live TV: whether a channel switches the TV to its frame rate, and to its dynamic range, as
    /// films and episodes do with the Apple TV's Match Content on. Off, the TV keeps its mode, and
    /// channels start sooner, without the blank of a mode change.
    var liveMatchFrameRate: Bool = Preferences.object(.liveMatchFrameRate) as? Bool ?? true {
        didSet { Preferences.set(liveMatchFrameRate, for: .liveMatchFrameRate) }
    }
    var liveMatchDynamicRange: Bool = Preferences.object(.liveMatchDynamicRange) as? Bool ?? true {
        didSet { Preferences.set(liveMatchDynamicRange, for: .liveMatchDynamicRange) }
    }

    /// Anti-pub Twitch : `delay` (VOD ~32 s), `mute` (Usher + mute), ou `off`.
    var twitchAdProtection: String = Preferences.string(.twitchAdProtection) ?? "delay" {
        didSet { Preferences.set(twitchAdProtection, for: .twitchAdProtection) }
    }

    /// Milliseconds, -1000 to 1000; positive plays the sound later than the picture.
    var audioDelayMs: Int = Preferences.integer(.audioDelayMs) {
        didSet { Preferences.set(audioDelayMs, for: .audioDelayMs) }
    }

    /// What the engine shapes the sound with, for these settings.
    var audioShaping: AudioShaping {
        AudioShaping(
            maxChannels: ["stereo": 2, "5.1": 6, "7.1": 8][audioChannels],
            dialogueGainDB: Double(dialogueBoost),
            compressor: nightMode ? .night : nil
        )
    }

    // MARK: Interface, under the web app's keys (lib/settings)

    /// Episodes not started show their pictures and names blurred until focused.
    var blurSpoilers: Bool { flag("blurSpoilers", false) }
    /// Search results in one grid, rather than a row each for movies and shows.
    var combineSearch: Bool { flag("combineSearch", false) }
    /// `small`, `medium` or `large` posters.
    var posterSize: String { text("posterSize", "small") }
    /// What shows under a poster: its title, its year, both or `none`.
    var posterLines: Set<String> {
        let raw = text("posterText", "title,year")
        return Set(raw.split(separator: ",").map(String.init).filter { ["title", "year"].contains($0) })
    }
    /// The theme's colours, `#rrggbb`, where the web app's theme set them.
    var accentColor: String? { custom["accentColor"].flatMap { $0.isEmpty ? nil : $0 } }
    var backgroundColor: String? { custom["backgroundColor"].flatMap { $0.isEmpty ? nil : $0 } }
    /// Changes when the theme or the language does, so the app draws itself again in them.
    var themeKey: String {
        "\(accentColor ?? "")|\(backgroundColor ?? "")|\(AppLanguage.resolve(text("language", "auto")))|\(tvNavigation)"
    }

    // MARK: Skipping and the next episode, under the web app's keys (lib/settings)

    /// `ask` offers a button, `skip` skips by itself, `none` leaves it, for Intro, Recap, Outro,
    /// Preview and Commercial. Intro is never auto-skipped: always offered as a button when enabled.
    func segmentAction(_ type: String) -> String {
        let action = text("segment\(type)", "ask")
        if type == "Intro", action == "skip" { return "ask" }
        return action
    }

    /// When the next episode is offered: at the credits (`credits`), near the end (`end`), or `off`.
    /// Offre « épisode suivant » dans le lecteur. Défaut off → fin = retour fiche.
    var nextPrompt: String { text("nextPrompt", "off") }
    /// Seconds before the end the offer comes, with no credits to go by.
    var nextLead: Double { number("nextLead", 30) }
    var nextCountdown: Double { number("nextCountdown", 15) }
    /// With no version in the same binge group, play the first rather than list them.
    var nextFallbackFirst: Bool { flag("nextFallbackFirst", true) }
    /// After this many episodes in a row with nobody pressing anything, ask first; 0 never asks.
    var stillWatching: Int { Int(number("stillWatching", 3)) }
    /// Where a file's chapters name an intro, credits, recap or preview, skip by them over IntroDB times.
    var chapterSkips: Bool { flag("chapterSkips", true) }
    /// Fetch intro / recap / credits timestamps from IntroDB (imdb_id).
    var introDB: Bool { flag("introDB", true) }
    /// Playing on passes over filler and recap episodes the server marks.
    var skipFillers: Bool { flag("skipFillers", true) }
    var skipRecaps: Bool { flag("skipRecaps", true) }
    /// An episode whose air date is still to come isn't played on to.
    var markUnaired: Bool { flag("markUnaired", true) }

    /// The player's own controls, kept on this Apple TV as the web app keeps them on each device.
    var seekStep: Int = Preferences.object(.seekStep) as? Int ?? 10 {
        didSet { Preferences.set(seekStep, for: .seekStep) }
    }
    /// The time left rather than the whole length beside the position.
    var showTimeLeft: Bool = Preferences.bool(.showTimeLeft) {
        didSet { Preferences.set(showTimeLeft, for: .showTimeLeft) }
    }
    /// The time of day in the player's top corner.
    var showClock: Bool = Preferences.object(.showClock) as? Bool ?? true {
        didSet { Preferences.set(showClock, for: .showClock) }
    }
    /// Pausing and skipping bring the controls up.
    var showOnPauseAndSkip: Bool = Preferences.object(.showOnPauseAndSkip) as? Bool ?? true {
        didSet { Preferences.set(showOnPauseAndSkip, for: .showOnPauseAndSkip) }
    }

    /// What the player needs of these, read as it starts.
    var playerRules: PlayerRules {
        PlayerRules(chapterSkips: chapterSkips, introDB: introDB, skipFillers: skipFillers,
                    skipRecaps: skipRecaps, markUnaired: markUnaired)
    }

    /// Lecture auto de l’épisode suivant. Défaut off (spécif. EnglobeD : retour fiche).
    var autoplayNext: Bool { configuration["EnableNextEpisodeAutoPlay"] as? Bool ?? false }
    var autoplayYouTubeNext: Bool {
        get { localData.settings.youtubeAutoplayNext }
        set { localData.updateSettings { $0.youtubeAutoplayNext = newValue } }
    }
    var youtubeSponsorBlock: Bool {
        get { flag("youtubeSponsorBlock", false) }
        set { set("youtubeSponsorBlock", newValue ? "1" : nil, fallback: "0") }
    }
    var youtubeLegacyNavigation: Bool {
        get { flag("youtubeLegacyNavigation", false) }
        set { set("youtubeLegacyNavigation", newValue ? "1" : nil, fallback: "0") }
    }
    var youtubeLegacyPlayer: Bool {
        get { flag("youtubeLegacyPlayer", false) }
        set { set("youtubeLegacyPlayer", newValue ? "1" : nil, fallback: "0") }
    }

    // MARK: YouTube

    private var localData: YouTubeLocalDataCenter { .shared }

    /// Nombre maximum de vidéos récentes conservées (défaut 8).
    var youtubeMaxRecents: Int {
        get { localData.settings.youtubeMaxRecents }
        set { localData.updateSettings { $0.youtubeMaxRecents = newValue } }
    }

    /// Qualité vidéo préférée (itag). nil = auto.
    var youtubePreferredQuality: Int? {
        get { localData.settings.youtubePreferredQualityItag }
        set { localData.updateSettings { $0.youtubePreferredQualityItag = newValue } }
    }

    /// Sous-titres automatiques sur les lives YouTube.
    var youtubeLiveCaptions: Bool {
        get { localData.settings.youtubeLiveCaptions }
        set { localData.updateSettings { $0.youtubeLiveCaptions = newValue } }
    }

    var youtubePlaybackPreferences: YouTubeLocalPlaybackPreferences {
        localData.playbackPreferences
    }

    var youtubeDVRWindowSeconds: Double? {
        get { localData.playbackPreferences.dvrWindowSeconds }
        set {
            localData.updatePlaybackPreferences { $0.dvrWindowSeconds = newValue }
        }
    }

    // MARK: YouTube Music

    var youtubeMusicLegacyHeader: Bool {
        get { flag("youtubeMusicLegacyHeader", false) }
        set { set("youtubeMusicLegacyHeader", newValue ? "1" : nil, fallback: "0") }
    }

    var youtubeMusicLegacyNowPlaying: Bool {
        get { flag("youtubeMusicLegacyNowPlaying", false) }
        set { set("youtubeMusicLegacyNowPlaying", newValue ? "1" : nil, fallback: "0") }
    }

    /// Lecture automatique du titre suivant dans la file.
    var youtubeMusicAutoplayNext: Bool {
        get { localData.settings.youtubeMusicAutoplayNext }
        set { localData.updateSettings { $0.youtubeMusicAutoplayNext = newValue } }
    }

    /// Afficher les paroles synchronisées LrcLib.
    var youtubeMusicLyrics: Bool {
        get { localData.settings.youtubeMusicLyrics }
        set { localData.updateSettings { $0.youtubeMusicLyrics = newValue } }
    }

    /// Continuer la lecture audio en arrière-plan.
    var youtubeMusicBackgroundAudio: Bool {
        get { localData.settings.youtubeMusicBackgroundAudio }
        set { localData.updateSettings { $0.youtubeMusicBackgroundAudio = newValue } }
    }

    /// Taille max de l'historique de file (défaut 50).
    var youtubeMusicMaxHistory: Int {
        get { localData.settings.youtubeMusicMaxHistory }
        set { localData.updateSettings { $0.youtubeMusicMaxHistory = newValue } }
    }

    var youtubeMusicShuffle: Bool {
        get { localData.settings.youtubeMusicShuffle }
        set { localData.updateSettings { $0.youtubeMusicShuffle = newValue } }
    }

    var youtubeMusicRepeat: YouTubeMusicRepeatMode {
        get { localData.settings.youtubeMusicRepeat }
        set { localData.updateSettings { $0.youtubeMusicRepeat = newValue } }
    }

    var youtubeMusicPlaybackRate: Double {
        get { localData.settings.youtubeMusicPlaybackRate }
        set { localData.updateSettings { $0.youtubeMusicPlaybackRate = newValue } }
    }

    var youtubeMusicPreferredQuality: Int? {
        get { localData.settings.youtubeMusicPreferredQualityItag }
        set { localData.updateSettings { $0.youtubeMusicPreferredQualityItag = newValue } }
    }

    var youtubeMusicPrefetchNext: Bool {
        get { localData.settings.youtubeMusicPrefetchNext }
        set { localData.updateSettings { $0.youtubeMusicPrefetchNext = newValue } }
    }

    /// Play starts the first version rather than listing them (the web app's `autoPlayFirst`).
    var autoPlayFirst: Bool { flag("autoPlayFirst", false) }

    /// The speakers TrueHD Atmos and DTS:X are rendered for. Kept on this Apple TV, as it's about
    /// the receiver it's plugged into; nil plays them as their 7.1 channels.
    var speakerChoice: String = Preferences.string(.audioSpeakers) ?? SpatialSpeakerLayout.l714.rawValue {
        didSet { Preferences.set(speakerChoice, for: .audioSpeakers) }
    }

    var speakers: SpatialSpeakerLayout? { SpatialSpeakerLayout(rawValue: speakerChoice) }

    /// Back on Home asks for a second press before leaving the app. Kept on this Apple TV.
    var preventAccidentalExit: Bool = Preferences.object(.preventAccidentalExit) as? Bool ?? true {
        didSet { Preferences.set(preventAccidentalExit, for: .preventAccidentalExit) }
    }

    /// Anime upscaling: anime plays through AetherEngine's line-art scaler. Kept on this Apple TV, as
    /// Upscaling anime, préférence locale.
    var animeUpscaling: Bool = Preferences.bool(.animeUpscaling) {
        didSet { Preferences.set(animeUpscaling, for: .animeUpscaling) }
    }

    /// Card previews: focus resting on a poster in a row opens it out, with its trailer. Kept on this
    /// Apple TV, as the web app keeps its own on each device, and on by default on a TV as there.
    var cardPreviews: Bool = Preferences.object(.cardPreviews) as? Bool ?? true {
        didSet { Preferences.set(cardPreviews, for: .cardPreviews) }
    }
    var cardTrailers: Bool = Preferences.object(.cardTrailers) as? Bool ?? true {
        didSet { Preferences.set(cardTrailers, for: .cardTrailers) }
    }
    var trailerSound: Bool = Preferences.object(.trailerSound) as? Bool ?? true {
        didSet { Preferences.set(trailerSound, for: .trailerSound) }
    }

    /// Where the app opens, as the web app's start page setting: kept on this Apple TV.
    var startPage: String = Preferences.string(.startPage) ?? "home" {
        didSet { Preferences.set(startPage, for: .startPage) }
    }

    /// Profil de coût UI. Seul endroit qui le construit.
    /// `thermalSerious` reprend `Motion.thermalRestricted` (sérieux ou critique).
    func performanceProfile(reduceMotion: Bool) -> PerformanceProfile {
        PerformanceProfile.make(
            light: flag("interface.lightMode", false),
            thermalSerious: Self.thermalIsSerious,
            reduceMotion: reduceMotion
        )
    }

    /// Même seuil que `Motion.thermalRestricted` : sérieux et critique.
    static var thermalIsSerious: Bool {
        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical: return true
        default: return false
        }
    }

    /// `auto` follows the Apple TV; `12` or `24` as chosen. Synced, as the web app's `timeFormat`.
    var timeFormat: String { text("timeFormat", "auto") }

    /// A time of day in the chosen format.
    func time(_ date: Date) -> String {
        switch timeFormat {
        case "12":
            Self.twelve.locale = AppLanguage.locale
            return Self.twelve.string(from: date)
        case "24": return Self.twentyFour.string(from: date)
        default: return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: AppLanguage.locale))
        }
    }

    private static let twelve: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private static let twentyFour: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    /// The web app's subtitle style, in the overlay's units (lib/subtitles/style.ts).
    var subtitleLook: SubtitleLook {
        var look = SubtitleLook()
        look.scale = ["small": 0.8, "normal": 1, "large": 1.25, "huge": 1.5][text("subtitleSize", "normal")] ?? 1
        look.bold = flag("subtitleBold", false)
        look.color = JSON.color(text("subtitleColor", "#ffffff")) ?? .white
        look.outlineColor = JSON.color(text("subtitleOutlineColor", "#000000")) ?? .black
        look.outlineSize = ["none": 0, "thin": 1, "normal": 1.65, "thick": 3][text("subtitleOutline", "normal")] ?? 1.65
        look.shadowSize = flag("subtitleShadow", false) ? 3 : 0
        look.fontFamily = SubtitleLook.family(text("subtitleFont", "default"))
        let opacity = number("subtitleBackgroundOpacity", 0)
        let background = JSON.color(text("subtitleBackgroundColor", "#000000")) ?? .black
        look.backColor = background.withAlphaComponent(opacity / 100)
        look.box = opacity > 0
        look.forceStyle = flag("subtitleOverrideStyled", false)
        look.position = 100 - number("subtitlePosition", 0)
        return look
    }
}

/// The synced playback settings the player follows.
struct PlayerRules {
    var chapterSkips = true
    var introDB = true
    var skipFillers = true
    var skipRecaps = true
    var markUnaired = true
}
