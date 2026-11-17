import AetherEngineFeatures
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

// Préférences locales EnglobeD (Stremio / IPTV / Twitch), UserDefaults.

@MainActor
final class Preferences: ObservableObject {
    /// Réglages synchronisables (clés texte).
    @Published private(set) var custom: [String: String] = [:]
    /// Configuration lecteur (langues audio/sous-titres, etc.).
    @Published private(set) var configuration: [String: Any] = [:]
    @Published private(set) var loaded = false

    private var pushTask: Task<Void, Never>?
    private static let localCustomKey = "englobed.prefs.custom"
    private static let localConfigKey = "englobed.prefs.configuration"

    /// Charge depuis le disque local (Stremio / IPTV / Twitch).
    func loadLocal() {
        if let saved = UserDefaults.standard.dictionary(forKey: Self.localCustomKey) as? [String: String] {
            custom = saved
        }
        if let data = UserDefaults.standard.data(forKey: Self.localConfigKey),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            configuration = json
        }
        // Intro : plus d’auto-skip — une ancienne valeur « skip » redevient le défaut « ask ».
        if custom["segmentIntro"] == "skip" {
            custom.removeValue(forKey: "segmentIntro")
            UserDefaults.standard.set(custom, forKey: Self.localCustomKey)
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
        UserDefaults.standard.set(custom, forKey: Self.localCustomKey)
    }

    // MARK: Configuration locale

    func configured<T>(_ key: String) -> T? { configuration[key] as? T }

    func configure(_ changes: [String: Any]) {
        configuration.merge(changes) { _, new in new }
        if let data = try? JSONSerialization.data(withJSONObject: configuration) {
            UserDefaults.standard.set(data, forKey: Self.localConfigKey)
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
    @Published var audioChannels: String = UserDefaults.standard.string(forKey: "audio.channels") ?? "auto" {
        didSet { UserDefaults.standard.set(audioChannels, forKey: "audio.channels") }
    }
    /// Raises the centre channel by this many dB: 0, 3, 6, 9 or 12.
    @Published var dialogueBoost: Int = UserDefaults.standard.integer(forKey: "audio.dialogueBoost") {
        didSet { UserDefaults.standard.set(dialogueBoost, forKey: "audio.dialogueBoost") }
    }
    @Published var nightMode: Bool = UserDefaults.standard.bool(forKey: "audio.nightMode") {
        didSet { UserDefaults.standard.set(nightMode, forKey: "audio.nightMode") }
    }
    /// How fast playback runs while Select is held on the video: 1.5, 2 or 3.
    @Published var holdRate: Double = UserDefaults.standard.object(forKey: "controls.holdRate") as? Double ?? 2 {
        didSet { UserDefaults.standard.set(holdRate, forKey: "controls.holdRate") }
    }
    @Published var seekPreviews: Bool = UserDefaults.standard.object(forKey: "controls.thumbnails") as? Bool ?? true {
        didSet { UserDefaults.standard.set(seekPreviews, forKey: "controls.thumbnails") }
    }

    /// The TV's navigation: `rail`, the docked rail down the side, or `top`, tabs across the top,
    /// as the web app's TV navigation setting offers (kept on this Apple TV).
    @Published var tvNavigation: String = UserDefaults.standard.string(forKey: "interface.tvNavigation") ?? "rail" {
        didSet { UserDefaults.standard.set(tvNavigation, forKey: "interface.tvNavigation") }
    }

    /// Live TV: whether a channel switches the TV to its frame rate, and to its dynamic range, as
    /// films and episodes do with the Apple TV's Match Content on. Off, the TV keeps its mode, and
    /// channels start sooner, without the blank of a mode change.
    @Published var liveMatchFrameRate: Bool = UserDefaults.standard.object(forKey: "live.matchFrameRate") as? Bool ?? true {
        didSet { UserDefaults.standard.set(liveMatchFrameRate, forKey: "live.matchFrameRate") }
    }
    @Published var liveMatchDynamicRange: Bool = UserDefaults.standard.object(forKey: "live.matchDynamicRange") as? Bool ?? true {
        didSet { UserDefaults.standard.set(liveMatchDynamicRange, forKey: "live.matchDynamicRange") }
    }

    /// Milliseconds, -1000 to 1000; positive plays the sound later than the picture.
    @Published var audioDelayMs: Int = UserDefaults.standard.integer(forKey: "audio.delayMs") {
        didSet { UserDefaults.standard.set(audioDelayMs, forKey: "audio.delayMs") }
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
    var posterSize: String { text("posterSize", "medium") }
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
    @Published var seekStep: Int = UserDefaults.standard.object(forKey: "controls.seekStep") as? Int ?? 10 {
        didSet { UserDefaults.standard.set(seekStep, forKey: "controls.seekStep") }
    }
    /// The time left rather than the whole length beside the position.
    @Published var showTimeLeft: Bool = UserDefaults.standard.bool(forKey: "controls.timeLeft") {
        didSet { UserDefaults.standard.set(showTimeLeft, forKey: "controls.timeLeft") }
    }
    /// The time of day in the player's top corner.
    @Published var showClock: Bool = UserDefaults.standard.object(forKey: "controls.clock") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showClock, forKey: "controls.clock") }
    }
    /// Pausing and skipping bring the controls up.
    @Published var showOnPauseAndSkip: Bool = UserDefaults.standard.object(forKey: "controls.showOnPauseAndSkip") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showOnPauseAndSkip, forKey: "controls.showOnPauseAndSkip") }
    }

    /// What the player needs of these, read as it starts.
    var playerRules: PlayerRules {
        PlayerRules(chapterSkips: chapterSkips, introDB: introDB, skipFillers: skipFillers,
                    skipRecaps: skipRecaps, markUnaired: markUnaired)
    }

    /// Lecture auto de l’épisode suivant. Défaut off (spécif. EnglobeD : retour fiche).
    var autoplayNext: Bool { configuration["EnableNextEpisodeAutoPlay"] as? Bool ?? false }

    /// Play starts the first version rather than listing them (the web app's `autoPlayFirst`).
    var autoPlayFirst: Bool { flag("autoPlayFirst", false) }

    /// The speakers TrueHD Atmos and DTS:X are rendered for. Kept on this Apple TV, as it's about
    /// the receiver it's plugged into; nil plays them as their 7.1 channels.
    @Published var speakerChoice: String = UserDefaults.standard.string(forKey: "audio.speakers") ?? SpatialSpeakerLayout.l714.rawValue {
        didSet { UserDefaults.standard.set(speakerChoice, forKey: "audio.speakers") }
    }

    var speakers: SpatialSpeakerLayout? { SpatialSpeakerLayout(rawValue: speakerChoice) }

    /// Back on Home asks for a second press before leaving the app. Kept on this Apple TV.
    @Published var preventAccidentalExit: Bool = UserDefaults.standard.object(forKey: "app.preventAccidentalExit") as? Bool ?? true {
        didSet { UserDefaults.standard.set(preventAccidentalExit, forKey: "app.preventAccidentalExit") }
    }

    /// Anime upscaling: anime plays through AetherEngine's line-art scaler. Kept on this Apple TV, as
    /// Upscaling anime, préférence locale.
    @Published var animeUpscaling: Bool = UserDefaults.standard.bool(forKey: "video.animeUpscaling") {
        didSet { UserDefaults.standard.set(animeUpscaling, forKey: "video.animeUpscaling") }
    }

    /// Card previews: focus resting on a poster in a row opens it out, with its trailer. Kept on this
    /// Apple TV, as the web app keeps its own on each device, and on by default on a TV as there.
    @Published var cardPreviews: Bool = UserDefaults.standard.object(forKey: "interface.cardPreviews") as? Bool ?? true {
        didSet { UserDefaults.standard.set(cardPreviews, forKey: "interface.cardPreviews") }
    }
    @Published var cardTrailers: Bool = UserDefaults.standard.object(forKey: "interface.cardTrailers") as? Bool ?? true {
        didSet { UserDefaults.standard.set(cardTrailers, forKey: "interface.cardTrailers") }
    }
    @Published var trailerSound: Bool = UserDefaults.standard.object(forKey: "interface.trailerSound") as? Bool ?? true {
        didSet { UserDefaults.standard.set(trailerSound, forKey: "interface.trailerSound") }
    }

    /// Where the app opens, as the web app's start page setting: kept on this Apple TV.
    @Published var startPage: String = UserDefaults.standard.string(forKey: "app.startPage") ?? "home" {
        didSet { UserDefaults.standard.set(startPage, forKey: "app.startPage") }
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

// MARK: - The page

/// A setting's choices, shown in a panel over the page.
private struct Chooser: Identifiable {
    let id = UUID()
    let title: String
    let options: [(label: String, value: String)]
    let current: String
    let choose: (String) -> Void
}

/// Three-letter language codes used by the language settings, with each language's English
/// name and its two-letter code, for its name in the app's language.
private let languageOptions: [(String, String, String)] = [
    ("eng", "English", "en"), ("spa", "Spanish", "es"), ("fre", "French", "fr"), ("ger", "German", "de"),
    ("ita", "Italian", "it"), ("por", "Portuguese", "pt"), ("dut", "Dutch", "nl"), ("swe", "Swedish", "sv"),
    ("nor", "Norwegian", "no"), ("dan", "Danish", "da"), ("fin", "Finnish", "fi"), ("pol", "Polish", "pl"),
    ("cze", "Czech", "cs"), ("hun", "Hungarian", "hu"), ("rum", "Romanian", "ro"), ("gre", "Greek", "el"),
    ("tur", "Turkish", "tr"), ("rus", "Russian", "ru"), ("ukr", "Ukrainian", "uk"), ("ara", "Arabic", "ar"),
    ("heb", "Hebrew", "he"), ("hin", "Hindi", "hi"), ("tam", "Tamil", "ta"), ("tel", "Telugu", "te"),
    ("tha", "Thai", "th"), ("vie", "Vietnamese", "vi"), ("ind", "Indonesian", "id"), ("may", "Malay", "ms"),
    ("fil", "Filipino", "fil"), ("jpn", "Japanese", "ja"), ("kor", "Korean", "ko"), ("chi", "Chinese", "zh"),
]

/// A language's name: the list's English one in English, else the system's name for it in the
/// app's language, as the web app names them (languageName in lib/languages.ts).
private func languageName(_ code: String) -> String {
    if code == "OriginalLanguage" { return L("Original language") }
    let english = languageOptions.first { $0.0 == code }
    if AppLanguage.current.hasPrefix("en"), let english { return english.1 }
    return AppLanguage.locale.localizedString(forLanguageCode: english?.2 ?? code)
        .map { $0.prefix(1).uppercased(with: AppLanguage.locale) + $0.dropFirst() }
        ?? english?.1 ?? code
}

struct SettingsView: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var services: StremioServicesHost
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var home: HomeStore
    @State private var chooser: Chooser?
    /// A newer release than this copy, which a sideloaded copy doesn't update to by itself.
    @State private var newer: String?
    @State private var pairingTMDB = false
    @State private var tmdbConfigured = TMDBKeychain.isConfigured
    @State private var pairingIPTV = false
    @State private var editingIPTVProviderId: String? = nil
    @State private var pairingTwitch = false
    @State private var iptvProviders: [IPTVProvider] = IPTVProviderStore.providers
    @State private var twitchLinked = TwitchTokenManager.shared.isLinked
    @State private var twitchName = TwitchTokenManager.shared.load()?.displayName
        ?? TwitchTokenManager.shared.load()?.login
    @State private var confirmLibraryReset = false
    @State private var libraryReimportBusy = false
    @State private var libraryReimportStatus = ""
    @State private var showLibraryLogs = false
    @State private var librarySessionLogs: [String] = []

    @State private var page: SettingsPage
    @FocusState private var tab: SettingsPage?

    /// You in the navigation opens Account; Settings opens Playback.
    init(start: SettingsPage = .playback) {
        _page = State(initialValue: start)
    }
    @Namespace private var settingsScope

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(24)) {
            PageTitle(text: L("Settings"))
            HStack(alignment: .top, spacing: Theme.px(32)) {
                tabs
                    .frame(width: Theme.px(260))
                // The page chosen at the side: its heading, then its cards, as the web app's settings.
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.px(28)) {
                        header(page)
                        pageContent(page)
                    }
                    .padding(.trailing, pageMargin)
                    .padding(.bottom, Theme.px(64))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentMargins(.top, Theme.px(8), for: .scrollContent)
                .id(page)
                .focusSection()
            }
            .padding(.leading, pageInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusScope(settingsScope)
        .ignoresSafeArea()
        .task { newer = await UpdateCheck.newer() }
        .fullScreenCover(isPresented: $pairingTMDB) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                TMDBPairingPanel {
                    services.tmdb.clearCache()
                    tmdbConfigured = true
                    pairingTMDB = false
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand { pairingTMDB = false }
            .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $pairingIPTV) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                IPTVPairingPanel(editingProviderId: editingIPTVProviderId) {
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                    editingIPTVProviderId = nil
                    pairingIPTV = false
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand {
                editingIPTVProviderId = nil
                pairingIPTV = false
            }
            .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $pairingTwitch) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                TwitchLinkView(
                    onLinked: {
                        twitchLinked = true
                        twitchName = TwitchTokenManager.shared.load()?.displayName
                            ?? TwitchTokenManager.shared.load()?.login
                        pairingTwitch = false
                    },
                    onCancel: { pairingTwitch = false }
                )
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand { pairingTwitch = false }
            .presentationBackground(.clear)
        }
        .fullScreenCover(item: $chooser) { chooser in
            ChooserPanel(chooser: chooser) { self.chooser = nil }
                .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $showLibraryLogs) {
            LibraryReimportLogPanel(text: libraryLogText) { showLibraryLogs = false }
                .presentationBackground(.clear)
        }
        .alert(L("Effacer et réimporter ?"), isPresented: $confirmLibraryReset) {
            Button(L("Annuler"), role: .cancel) {}
            Button(L("Effacer et réimporter"), role: .destructive) {
                Task { await reimportStremioLibrary() }
            }
        } message: {
            Text(L("Vide la progression locale sur cette Apple TV, puis recharge la bibliothèque depuis votre compte Stremio."))
        }
    }

    private var libraryLogText: String {
        if !librarySessionLogs.isEmpty {
            return librarySessionLogs.joined(separator: "\n")
        }
        return AppLog.recent
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.contains(" Library:") }
            .joined(separator: "\n")
    }

    @ViewBuilder private func pageContent(_ page: SettingsPage) -> some View {
        switch page {
        case .playback:
            section(nil, note: L("Kept on this Apple TV.")) {
                toggle(L("Auto-play the first version"), key: "autoPlayFirst", fallback: false)
                toggle(L("Find versions when a title opens"), key: "preloadVersions", fallback: false)
                note(L("Looks for versions as soon as a title's page opens, so Play and the version list don't wait. Each title you open is looked up, even if you don't play it."))
                note(prefs.autoPlayFirst
                    ? L("Play starts the first version, and resuming goes back to the version you were watching. Hold select on a title and choose Choose a version to pick instead.")
                    : L("Play lists the versions to choose from, but resuming goes back to the version you were watching. Hold select on a title and choose Play straight away to start the first."))
            }
            section(L("Skipping and the next episode"), note: L("Intros, recaps and credits come from IntroDB when an IMDb id is known, and from the file's chapters when present.")) {
                toggle(L("Use IntroDB"), key: "introDB", fallback: true)
                note(L("When on, the player looks up intro, recap and credits times on IntroDB for the current episode or movie."))
                // Intro : bouton proposé uniquement (jamais automatique).
                synced(L("Intros"), key: "segmentIntro", fallback: "ask",
                       options: [(L("Show a skip button"), "ask"), (L("Don't skip"), "none")])
                note(L("The skip intro button is offered during the intro; it is never skipped automatically."))
                ForEach([("Recap", L("Recaps")), ("Outro", L("Credits")), ("Preview", L("Previews")), ("Commercial", L("Ads"))], id: \.0) { entry in
                    synced(entry.1, key: "segment\(entry.0)", fallback: "ask",
                           options: [(L("Show a skip button"), "ask"), (L("Skip automatically"), "skip"), (L("Don't skip"), "none")])
                }
                toggle(L("Skip by the file's chapters"), key: "chapterSkips", fallback: true)
                row(L("Play the next episode automatically"), value: prefs.autoplayNext ? L("On") : L("Off")) {
                    prefs.configure(["EnableNextEpisodeAutoPlay": !prefs.autoplayNext])
                }
                synced(L("Offer the next episode"), key: "nextPrompt", fallback: "off",
                       options: [(L("Never"), "off"), (L("At the credits"), "credits"), (L("Near the end"), "end")])
                synced(L("Without credits, offer it"), key: "nextLead", fallback: "30",
                       options: [15, 30, 45, 60, 90, 120].map { (L("%ld seconds before the end", $0), String($0)) })
                synced(L("Countdown"), key: "nextCountdown", fallback: "15",
                       options: [5, 10, 15, 30].map { (L("%ld seconds", $0), String($0)) })
                toggle(L("Play the first version when none matches"), key: "nextFallbackFirst", fallback: true)
                toggle(L("Skip filler episodes"), key: "skipFillers", fallback: true)
                toggle(L("Skip recap episodes"), key: "skipRecaps", fallback: true)
                toggle(L("Wait for episodes to air"), key: "markUnaired", fallback: true)
                synced(L("Ask if you are still watching"), key: "stillWatching", fallback: "3",
                       options: [(L("Never"), "0")] + [2, 3, 4, 5, 8].map { (L("After %ld episodes", $0), String($0)) })
                note(L("Par défaut, la fin d’un épisode ferme le lecteur et rouvre la fiche de la série. L’auto-play et l’offre « suivant » restent optionnels."))
            }
            section(L("Player controls"), note: L("Kept on this Apple TV.")) {
                row(L("Skip step"), value: L("%ld seconds", prefs.seekStep)) {
                    chooser = Chooser(title: L("Skip step"), options: [5, 10, 15, 30].map { (L("%ld seconds", $0), String($0)) },
                                      current: String(prefs.seekStep)) { prefs.seekStep = Int($0) ?? 10 }
                }
                row(L("Show time left"), value: prefs.showTimeLeft ? L("On") : L("Off")) { prefs.showTimeLeft.toggle() }
                row(L("Show the clock"), value: prefs.showClock ? L("On") : L("Off")) { prefs.showClock.toggle() }
                row(L("Held speed"), value: L("%@×", rateName(prefs.holdRate))) {
                    chooser = Chooser(title: L("Held speed"), options: [1.5, 2, 3].map { (L("%@×", rateName($0)), String($0)) },
                                      current: String(prefs.holdRate)) { prefs.holdRate = Double($0) ?? 2 }
                }
                note(L("How fast playback runs while you hold Select on the video."))
                row(L("Seek bar previews"), value: prefs.seekPreviews ? L("On") : L("Off")) { prefs.seekPreviews.toggle() }
                row(L("Show the controls on pause and skip"), value: prefs.showOnPauseAndSkip ? L("On") : L("Off")) {
                    prefs.showOnPauseAndSkip.toggle()
                }
            }
            section(L("Live TV"), note: L("Kept on this Apple TV. Each works with the Apple TV's own Match Content setting on.")) {
                row(L("Match frame rate"), value: prefs.liveMatchFrameRate ? L("On") : L("Off")) { prefs.liveMatchFrameRate.toggle() }
                row(L("Match dynamic range"), value: prefs.liveMatchDynamicRange ? L("On") : L("Off")) { prefs.liveMatchDynamicRange.toggle() }
                note(L("Off, the TV keeps the mode it's in when a channel starts, so channels start sooner, without the blank of a mode change."))
            }
            section(L("Video"), note: nil) {
                row(L("Anime upscaling"), value: prefs.animeUpscaling ? L("On") : L("Off")) {
                    prefs.animeUpscaling.toggle()
                }
                note(L("Anime up to 1080p is upscaled for your TV with Anime4K's line-art network, for sharper lines. Applies to titles with an anime database id, and only to SDR video. Changes take effect from the next title."))
            }
        case .audio:
            // The web app's Audio and Subtitles pages: the account's languages and track choice.
            section(nil, note: L("Kept on this Apple TV.")) {
                row(L("Audio language"), value: listLabel(prefs.languages(list: "AudioLanguages", one: "AudioLanguagePreference"), none: L("The file's default"))) {
                    chooseLanguage(L("Audio language"), list: "AudioLanguages", one: "AudioLanguagePreference", original: true)
                }
                if let types = prefs.audioTypes {
                    row(L("Audio types"), value: types.map(\.label).joined(separator: " › ")) {
                        rank(L("Audio types"), types.map { ($0.label, $0.rawValue) }) { prefs.configure(["AudioTypes": $0]) }
                    }
                    note(L("When a version has more than one kind of audio track, the first of these it has plays."))
                }
                configToggle(L("Remember picks per show"), key: "RememberAudioSelections", on: prefs.rememberAudio)
                note(L("An audio track you pick while watching a show sets the language for its other episodes. Picking what the settings above would play forgets it."))
            }
            // Only a build with the height channel components has anything to set here.
            // The web app's Output and Sound cards, kept on this Apple TV.
            section(L("Sound"), note: L("Kept on this Apple TV.")) {
                row(L("Channels"), value: channelName(prefs.audioChannels)) {
                    chooser = Chooser(title: L("Channels"), options: ["auto", "stereo", "5.1", "7.1"].map { (channelName($0), $0) },
                                      current: prefs.audioChannels) { prefs.audioChannels = $0 }
                }
                note(L("What your speakers or receiver take. Surround sound with more is mixed down, with its dialogue kept in."))
                row(L("Dialogue boost"), value: boostName(prefs.dialogueBoost)) {
                    chooser = Chooser(title: L("Dialogue boost"), options: [0, 3, 6, 9, 12].map { (boostName($0), String($0)) },
                                      current: String(prefs.dialogueBoost)) { prefs.dialogueBoost = Int($0) ?? 0 }
                }
                note(L("Raises the centre channel, where surround sound puts dialogue. Not for sound passed through."))
                row(L("Night mode"), value: prefs.nightMode ? L("On") : L("Off")) { prefs.nightMode.toggle() }
                note(L("Evens out loud and quiet scenes, for listening at a low volume. Not for sound passed through."))
                row(L("Delay: %@", delayName(prefs.audioDelayMs)), value: "") {
                    chooser = Chooser(title: L("Delay: %@", delayName(prefs.audioDelayMs)),
                                      options: stride(from: -1000, through: 1000, by: 50).map { (delayName($0), String($0)) },
                                      current: String(prefs.audioDelayMs)) { prefs.audioDelayMs = Int($0) ?? 0 }
                }
                note(L("Below zero plays the sound earlier, as for wireless headphones that lag behind the picture."))
            }
            if AetherEngine.OptionalComponent.trueHDObjectAudio.isBuiltIn || AetherEngine.OptionalComponent.dtsxObjectAudio.isBuiltIn {
                section(L("Atmos and DTS:X"), note: L("TrueHD Atmos and DTS:X play with their height channels, rendered for your speakers and sent to your receiver as Dolby MAT. Needs tvOS 26. DTS:X needs 7.1.4 or 9.1.6.")) {
                    row(L("Atmos and DTS:X speakers"), value: speakerName(prefs.speakerChoice)) {
                        var options: [(label: String, value: String)] = [(label: L("Off: play the 7.1 channels"), value: "off")]
                        for layout in SpatialSpeakerLayout.allCases {
                            options.append((label: speakerName(layout.rawValue), value: layout.rawValue))
                        }
                        chooser = Chooser(title: L("Atmos and DTS:X speakers"), options: options, current: prefs.speakerChoice) {
                            prefs.speakerChoice = $0
                        }
                    }
                }
            }
        case .subtitles:
            section(nil, note: nil) {
                row(L("Subtitle language"), value: listLabel(prefs.languages(list: "SubtitleLanguages", one: "SubtitleLanguagePreference"), none: L("Any"))) {
                    chooseLanguage(L("Subtitle language"), list: "SubtitleLanguages", one: "SubtitleLanguagePreference", original: false)
                }
                row(L("Subtitles"), value: modeName(prefs.subtitleMode)) {
                    chooser = Chooser(
                        title: L("Subtitles"),
                        options: ["Default", "Smart", "Always", "OnlyForced", "None"].map { (modeName($0), $0) },
                        current: prefs.subtitleMode
                    ) { prefs.configure(["SubtitleMode": $0]) }
                }
                if let types = prefs.subtitleTypes {
                    row(L("Subtitle types"), value: types.map(\.label).joined(separator: " › ")) {
                        rank(L("Subtitle types"), types.map { ($0.label, $0.rawValue) }) { prefs.configure(["SubtitleTypes": $0]) }
                    }
                    note(L("When a version has more than one subtitle in your language, the first of these it has shows. Commentary comes last."))
                }
                if let only = prefs.listOnlyMyLanguages {
                    configToggle(L("List only my languages"), key: "ListPreferredSubtitlesOnly", on: only)
                    note(L("The player's subtitle menu lists subtitles in your languages, ones without a language and the one on. The rest wait under More languages."))
                }
                configToggle(L("Remember picks per show"), key: "RememberSubtitleSelections", on: prefs.rememberSubtitles)
                note(L("Subtitles you pick or turn off while watching a show stay that way for its other episodes. Picking what the settings above would show forgets it."))
            }
            section(L("Subtitle style"), note: L("Kept on this Apple TV.")) {
                synced(L("Size"), key: "subtitleSize", fallback: "normal",
                       options: [(L("Small"), "small"), (L("Normal"), "normal"), (L("Large"), "large"), (L("Huge"), "huge")])
                synced(L("Font"), key: "subtitleFont", fallback: "default",
                       options: [(L("The player's own"), "default"), (L("Sans serif"), "sans-serif"), (L("Serif"), "serif"),
                                 (L("Monospace"), "monospace"), (L("Casual"), "casual"), (L("Cursive"), "cursive")])
                synced(L("Text colour"), key: "subtitleColor", fallback: "#ffffff",
                       options: [(L("White"), "#ffffff"), (L("Yellow"), "#ffff00"), (L("Light grey"), "#d1d1d1"),
                                 (L("Cyan"), "#00ffff"), (L("Green"), "#00ff00")])
                toggle(L("Bold"), key: "subtitleBold", fallback: false)
                synced(L("Outline"), key: "subtitleOutline", fallback: "normal",
                       options: [(L("None"), "none"), (L("Thin"), "thin"), (L("Normal"), "normal"), (L("Thick"), "thick")])
                synced(L("Outline colour"), key: "subtitleOutlineColor", fallback: "#000000", options: subtitleColours)
                toggle(L("Shadow"), key: "subtitleShadow", fallback: false)
                synced(L("Background"), key: "subtitleBackgroundOpacity", fallback: "0",
                       options: [(L("None"), "0"), (L("Faint"), "25"), (L("Half"), "50"), (L("Strong"), "75"), (L("Solid"), "100")])
                if prefs.number("subtitleBackgroundOpacity", 0) > 0 {
                    synced(L("Background colour"), key: "subtitleBackgroundColor", fallback: "#000000", options: subtitleColours)
                }
                synced(L("Height"), key: "subtitlePosition", fallback: "0",
                       options: [(L("Lowest"), "-3"), (L("Normal"), "0"), (L("Raised a little"), "5"), (L("Raised"), "10"), (L("High"), "20")])
                toggle(L("Override styled subtitles"), key: "subtitleOverrideStyled", fallback: false)
                SubtitlePreview(look: prefs.subtitleLook)
                    .frame(width: Theme.px(480), height: Theme.px(270))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous))
                    .padding(Theme.px(12))
            }
        case .interface:
            section(nil, note: nil) {
                row(L("Navigation"), value: prefs.tvNavigation == "top" ? L("Top bar") : L("Rail")) {
                    chooser = Chooser(title: L("Navigation"), options: [(L("Rail"), "rail"), (L("Top bar"), "top")],
                                      current: prefs.tvNavigation) { prefs.tvNavigation = $0 }
                }
                row(L("Start page"), value: Place(rawValue: prefs.startPage)?.name ?? Place.home.name) {
                    chooser = Chooser(
                        title: L("Start page"),
                        options: Place.startPages.map { ($0.name, $0.rawValue) },
                        current: prefs.startPage
                    ) { prefs.startPage = $0 }
                }
                toggle(L("Merge continue watching and next up"), key: "mergeNextUp", fallback: false)
                row(L("Card previews"), value: prefs.cardPreviews ? L("On") : L("Off")) { prefs.cardPreviews.toggle() }
                if prefs.cardPreviews {
                    row(L("Trailers in card previews"), value: prefs.cardTrailers ? L("On") : L("Off")) { prefs.cardTrailers.toggle() }
                    row(L("Trailer sound"), value: prefs.trailerSound ? L("On") : L("Off")) { prefs.trailerSound.toggle() }
                }
                toggle(L("Combine movie and show results"), key: "combineSearch", fallback: false)
                toggle(L("Blur episodes you haven't started"), key: "blurSpoilers", fallback: false)
                synced(L("Poster size"), key: "posterSize", fallback: "medium",
                       options: [(L("Small"), "small"), (L("Medium"), "medium"), (L("Large"), "large")])
                synced(L("Poster text"), key: "posterText", fallback: "title,year",
                       options: [(L("Title and year"), "title,year"), (L("Title"), "title"), (L("Year"), "year"), (L("None"), "none")])
                row(L("Prevent accidental exit"), value: prefs.preventAccidentalExit ? L("On") : L("Off")) {
                    prefs.preventAccidentalExit.toggle()
                }
                note(prefs.preventAccidentalExit
                    ? L("Back on Home shows “Press Back again to leave”, and only a second press leaves the app.")
                    : L("Back on Home leaves the app straight away."))
            }
            // The web app's Language card: its language and clock, synced.
            section(L("Language"), note: L("Titles and synopses follow Stremio addons and metadata language.")) {
                synced(L("App language"), key: "language", fallback: "auto",
                       options: [(L("System (%@)", AppLanguage.name(AppLanguage.system)), "auto")]
                           + AppLanguage.catalogues.map { (AppLanguage.name($0.id), $0.id) }
                               .sorted { $0.0.localizedCompare($1.0) == .orderedAscending })
                synced(L("Time format"), key: "timeFormat", fallback: "auto",
                       options: [(L("Automatic"), "auto"), (L("12-hour"), "12"), (L("24-hour"), "24")])
            }
        case .theme:
            section(nil, note: L("Kept on this Apple TV.")) {
                synced(L("Accent colour"), key: "accentColor", fallback: "",
                       options: [(L("Default"), ""), (L("Blue"), "#3b82f6"), (L("Sky"), "#0ea5e9"), (L("Teal"), "#14b8a6"),
                                 (L("Green"), "#22c55e"), (L("Amber"), "#f59e0b"), (L("Orange"), "#f97316"), (L("Red"), "#ef4444"),
                                 (L("Pink"), "#ec4899"), (L("Violet"), "#8b5cf6")])
                toggle(L("Background from artwork"), key: "artBackground", fallback: false)
                synced(L("Background"), key: "backgroundColor", fallback: "",
                       options: [(L("Default"), ""), (L("Black"), "#000000"), (L("Charcoal"), "#1c1c1f"), (L("Slate"), "#1e2836"),
                                 (L("Navy"), "#0a1846"), (L("Plum"), "#24102e"), (L("Forest"), "#0c2018"), (L("Maroon"), "#2a0c12")])
            }
        case .account:
            section(nil, note: nil) {
                fact(L("Compte"), "Stremio")
                fact(L("Signed in as"), session.userEmail ?? session.userName ?? "")
                fact(L("Addons"), "\(services.installed.count)/\(services.allAddons.count)")
                row(L("Refresh addons"), value: services.addonsLoading ? L("…") : "") {
                    Task { await session.refreshAddons() }
                }
                if let err = services.addonsError {
                    note(err)
                }
                note(L("Disable or reorder addons on this Apple TV. Refresh reloads the list from your Stremio account; local order and off switches stay here."))
                ForEach(Array(services.managedAddons.enumerated()), id: \.element.id) { index, addon in
                    addonManageRow(addon, index: index, total: services.managedAddons.count)
                }
                fact(L("TMDB"), tmdbConfigured ? L("Configuré") : L("Non configuré"))
                row(L("Configurer TMDB (QR)"), value: "") { pairingTMDB = true }
                if tmdbConfigured {
                    Button(L("Effacer le jeton TMDB")) {
                        TMDBKeychain.token = nil
                        services.tmdb.clearCache()
                        tmdbConfigured = false
                    }
                    .buttonStyle(SoftPillStyle())
                }
                if let tmdbError = services.tmdb.lastError, !tmdbError.isEmpty {
                    note(tmdbError)
                }
                note(L("Métadonnées d’affichage en français uniquement. Les ids Stremio restent la référence pour lecture et sync."))
                fact(
                    L("IPTV"),
                    iptvProviders.isEmpty
                        ? L("Non configuré")
                        : L("%ld fournisseur(s)", iptvProviders.count)
                )
                row(L("Ajouter un fournisseur IPTV (QR)"), value: "") {
                    editingIPTVProviderId = nil
                    pairingIPTV = true
                }
                ForEach(Array(iptvProviders.enumerated()), id: \.element.id) { index, provider in
                    iptvProviderRow(provider, index: index, total: iptvProviders.count)
                }
                if !iptvProviders.isEmpty {
                    Button(L("Tout effacer (IPTV)")) {
                        IPTVProviderStore.providers = []
                        iptvProviders = []
                        IPTVStore.shared.providersChanged()
                    }
                    .buttonStyle(SoftPillStyle())
                }
                note(L("Plusieurs fournisseurs Xtream / M3U : chaînes et lecture live depuis Live TV. Un échec n’empêche pas les autres."))
                fact(L("Twitch"), twitchLinked ? (twitchName ?? L("Linked")) : L("Not linked"))
                row(L("Connect Twitch (QR)"), value: "") { pairingTwitch = true }
                if twitchLinked {
                    Button(L("Disconnect Twitch")) {
                        try? TwitchTokenManager.shared.clear()
                        twitchLinked = false
                        twitchName = nil
                    }
                    .buttonStyle(SoftPillStyle())
                }
                note(L("Device code login for Following, Trending, Categories, and live playback from the Twitch page."))
                Button(L("Se déconnecter")) { session.signOut() }
                    .buttonStyle(SoftPillStyle())
                    .padding(.top, Theme.px(4))
            }
        case .data:
            section(L("Bibliothèque Stremio"), note: L("Cache local de progression et marques « vu » sur cette Apple TV. Le compte cloud n’est pas effacé.")) {
                row(
                    L("Effacer puis réimporter"),
                    value: libraryReimportBusy ? L("…") : libraryReimportStatus
                ) {
                    guard !libraryReimportBusy else { return }
                    confirmLibraryReset = true
                }
                note(L("Supprime library.json local, vide Continuer / Suivant, puis pull forcé depuis Stremio."))
                row(L("Voir les logs"), value: librarySessionLogs.isEmpty ? "" : L("%ld lignes", librarySessionLogs.count)) {
                    showLibraryLogs = true
                }
                note(L("Journal détaillé : inventaire, chaque série/épisode VU aligné, erreurs meta/bitfield/ancre."))
            }
        case .about:
            section(nil, note: nil) {
                fact(L("App"), "EnglobeD \(AppInfo.version)")
                if let newer {
                    fact(L("Update"), L("Version %@ is out. Install it the way you installed this copy.", newer))
                }
                fact(L("Player"), AppInfo.player)
                note(L("EnglobeD — app Apple TV native (Stremio, IPTV, Twitch). Fork AGPL-3.0 d’aiostreams-ios (partie TV). AetherEngine LGPL-3.0, FFmpeg LGPL-2.1+, libdovi et Anime4K (Copyright (c) 2019-2021 bloc97) MIT, police Inter sous SIL Open Font License. Non affilié à Stremio, Twitch, AIOStreams ou AetherEngine."))
                note(L("This product uses the TMDB API but is not endorsed or certified by TMDB."))
            }
        }
    }

    // MARK: Tabs and cards, as the web app's settings (app/settings)

    /// The pages down the side, in the web app's two cards, Watching and App. Moving onto one opens it.
    private var tabs: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            tabGroup(L("Watching"), SettingsPage.allCases.filter(\.watching))
            tabGroup(L("App"), SettingsPage.allCases.filter { !$0.watching })
        }
        .focusSection()
        .onChange(of: tab) { _, focused in if let focused { page = focused } }
    }

    private func tabGroup(_ title: String, _ pages: [SettingsPage]) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(2)) {
            Text(title.uppercased(with: AppLanguage.locale))
                .font(Theme.font(Theme.xs, .semibold))
                .tracking(Theme.px(1))
                .foregroundStyle(Theme.gray400)
                .padding(.horizontal, Theme.px(12))
                .padding(.vertical, Theme.px(4))
            ForEach(pages) { item in
                Button { page = item } label: {
                    HStack(spacing: Theme.px(12)) {
                        Image(systemName: item.icon)
                            .font(.system(size: Theme.px(18)))
                            .frame(width: Theme.px(24))
                        Text(item.name).font(Theme.font(Theme.base, .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Theme.px(12))
                    .frame(height: Theme.px(44))
                }
                .buttonStyle(SettingsTabStyle(selected: item == page))
                .focused($tab, equals: item)
                .prefersDefaultFocus(item == page, in: settingsScope)
            }
        }
        .padding(Theme.px(8))
        .background(SettingsCardShape())
    }

    /// The page's icon, name and what it holds, above its cards.
    private func header(_ page: SettingsPage) -> some View {
        HStack(spacing: Theme.px(12)) {
            Image(systemName: page.icon)
                .font(.system(size: Theme.px(24)))
                .foregroundStyle(Theme.ring)
                .frame(width: Theme.px(28), height: Theme.px(28))
                .padding(Theme.px(10))
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                        .fill(LinearGradient(colors: [Theme.brand500.opacity(0.1), Color.purple.opacity(0.1)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                            .stroke(Theme.brand500.opacity(0.15), lineWidth: Theme.px(1)))
                )
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                Text(page.name).font(Theme.font(Theme.xl, .semibold))
                Text(page.detail).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray400)
            }
        }
    }

    /// A card: its title and note above, its rows inside with a line between each, a note kept
    /// with the row before it.
    private func section<Content: View>(_ title: String?, note: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            if title != nil || note != nil {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    if let title { Text(title).font(Theme.font(Theme.base, .semibold)) }
                    if let note { Text(note).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400) }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content()) { subviews in
                    ForEach(subviews.indices, id: \.self) { index in
                        if index > 0 && !subviews[index].containerValues.settingsNote {
                            Rectangle()
                                .fill(Color(white: 55 / 255).opacity(0.4))
                                .frame(height: Theme.px(2))
                        }
                        subviews[index]
                    }
                }
            }
            .padding(Theme.px(4))
            .background(SettingsCardShape())
        }
        .focusSection()
    }

    private func row(_ title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.px(16)) {
                Text(title).font(Theme.font(Theme.base, .medium))
                Spacer(minLength: Theme.px(16))
                Text(value).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray400).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: Theme.px(12), weight: .semibold)).foregroundStyle(Theme.gray500)
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(52))
        }
        .buttonStyle(RowStyle(radius: Theme.px(10)))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(spacing: Theme.px(16)) {
            Text(label).font(Theme.font(Theme.base, .semibold))
            Spacer(minLength: Theme.px(16))
            Text(value).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray300).lineLimit(1)
        }
        .padding(.horizontal, Theme.px(12))
        .frame(minHeight: Theme.px(52))
    }

    private func synced(_ title: String, key: String, fallback: String, options: [(String, String)]) -> some View {
        let current = prefs.text(key, fallback)
        return row(title, value: options.first { $0.1 == current }?.0 ?? current) {
            chooser = Chooser(title: title, options: options.map { ($0.0, $0.1) }, current: current) {
                prefs.set(key, $0, fallback: fallback)
            }
        }
    }

    private func toggle(_ title: String, key: String, fallback: Bool) -> some View {
        let on = prefs.flag(key, fallback)
        return row(title, value: on ? L("On") : L("Off")) {
            prefs.set(key, on ? "0" : "1", fallback: fallback ? "1" : "0")
        }
    }

    private func listLabel(_ codes: [String], none: String) -> String {
        codes.isEmpty ? none : codes.map(languageName).joined(separator: ", ")
    }

    /// Puts the chosen language first, keeping the others the web app may have listed after it.
    private func chooseLanguage(_ title: String, list: String, one: String, original: Bool) {
        let current = prefs.languages(list: list, one: one)
        var options: [(label: String, value: String)] = [(original ? L("The file's default") : L("Any"), "")]
        if original { options.append((L("Original language"), "OriginalLanguage")) }
        options += languageOptions.map { (languageName($0.0), $0.0) }
        chooser = Chooser(title: title, options: options, current: current.first ?? "") { code in
            if code.isEmpty {
                prefs.configure([list: [String](), one: NSNull()])
            } else {
                let next = [code] + current.filter { $0 != code }
                prefs.configure([list: next, one: code])
            }
        }
    }

    /// Une ligne fournisseur IPTV : activer / réordonner / éditer / supprimer.
    @ViewBuilder
    private func iptvProviderRow(_ provider: IPTVProvider, index: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            HStack(spacing: Theme.px(12)) {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(provider.name)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(1)
                    Text(provider.credentials.kind == .xtream ? "Xtream" : "M3U")
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray500)
                        .lineLimit(1)
                }
                Spacer(minLength: Theme.px(8))
                Button {
                    IPTVProviderStore.setEnabled(id: provider.id, enabled: !provider.isEnabled)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                } label: {
                    Text(provider.isEnabled ? L("On") : L("Off"))
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(provider.isEnabled ? Theme.ring : Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .padding(.vertical, Theme.px(8))
                        .background(
                            Capsule().fill(provider.isEnabled ? Theme.brand500.opacity(0.2) : Color(white: 40 / 255))
                        )
                }
                .buttonStyle(.plain)
                Button {
                    IPTVProviderStore.move(id: provider.id, by: -1)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: Theme.px(14), weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index == 0)
                .opacity(index == 0 ? 0.35 : 1)
                Button {
                    IPTVProviderStore.move(id: provider.id, by: 1)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: Theme.px(14), weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index >= total - 1)
                .opacity(index >= total - 1 ? 0.35 : 1)
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(56))
            HStack(spacing: Theme.px(12)) {
                Button(L("Modifier (QR)")) {
                    editingIPTVProviderId = provider.id
                    pairingIPTV = true
                }
                .buttonStyle(SoftPillStyle())
                Button(L("Supprimer")) {
                    IPTVProviderStore.remove(id: provider.id)
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                }
                .buttonStyle(SoftPillStyle())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.px(12))
            .padding(.bottom, Theme.px(8))
        }
    }

    /// Une ligne addon : activer / désactiver + monter / descendre (ordre local).
    @ViewBuilder
    private func addonManageRow(_ addon: InstalledAddon, index: Int, total: Int) -> some View {
        let enabled = AddonLocalPrefs.isEnabled(addon.id)
        VStack(alignment: .leading, spacing: Theme.px(4)) {
            HStack(spacing: Theme.px(12)) {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(addon.manifest.name)
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(1)
                    Text(addon.manifest.id)
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray500)
                        .lineLimit(1)
                }
                Spacer(minLength: Theme.px(8))
                Button {
                    services.setAddonEnabled(id: addon.id, enabled: !enabled)
                } label: {
                    Text(enabled ? L("On") : L("Off"))
                        .font(Theme.font(Theme.sm, .semibold))
                        .foregroundStyle(enabled ? Theme.ring : Theme.gray400)
                        .padding(.horizontal, Theme.px(12))
                        .padding(.vertical, Theme.px(8))
                        .background(
                            Capsule().fill(enabled ? Theme.brand500.opacity(0.2) : Color(white: 40 / 255))
                        )
                }
                .buttonStyle(.plain)
                Button {
                    services.moveAddon(id: addon.id, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: Theme.px(14), weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index == 0)
                .opacity(index == 0 ? 0.35 : 1)
                Button {
                    services.moveAddon(id: addon.id, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: Theme.px(14), weight: .semibold))
                        .frame(width: Theme.px(36), height: Theme.px(36))
                }
                .buttonStyle(.plain)
                .disabled(index >= total - 1)
                .opacity(index >= total - 1 ? 0.35 : 1)
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(56))
        }
    }

    /// Vide le cache bibliothèque local puis re-pull Stremio, avec logs tag `Library`.
    @MainActor
    private func reimportStremioLibrary() async {
        guard !libraryReimportBusy else { return }
        libraryReimportBusy = true
        libraryReimportStatus = L("…")
        librarySessionLogs = []
        defer { libraryReimportBusy = false }

        func log(_ message: String, warn: Bool = false) {
            if warn {
                AppLog.warn("Library", message)
            } else {
                AppLog.info("Library", message)
            }
            let stamp = ISO8601DateFormatter().string(from: Date())
            librarySessionLogs.append("\(stamp) \(warn ? "W" : "I") Library: \(AppLog.redact(message))")
        }

        let beforeBoard = session.services.library.libraryBoard().count
        let beforeCV = session.services.library.continueWatching().count
        log("réimport demandé — \(beforeBoard) entrées locales, \(beforeCV) continuer")

        session.services.library.clear()
        home.resume = []
        home.nextUp = []
        TopShelfStore.save(.init(sections: []))
        log("cache local effacé (library.json + Continuer / Suivant + Top Shelf)")

        do {
            _ = try await session.services.library.pull(force: true)
            let boardItems = session.services.library.libraryBoard()
            let board = boardItems.count
            let cv = session.services.library.continueWatching().count
            log("pull OK — \(board) entrées, \(cv) continuer")
            libraryReimportStatus = L("Diagnostic…")
            await StremioLibraryBridge.logWatchedImportDiagnostics(
                items: boardItems,
                session: session
            ) { message, warn in
                log(message, warn: warn)
            }
            libraryReimportStatus = L("%ld titres", board)
            showLibraryLogs = true
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        } catch {
            log(error.localizedDescription, warn: true)
            libraryReimportStatus = L("Échec")
            showLibraryLogs = true
        }
    }

    /// Help under the row before it, in the same card, with no line between.
    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(Theme.sm))
            .foregroundStyle(Theme.gray400)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.px(12))
            .padding(.bottom, Theme.px(12))
            .containerValue(\.settingsNote, true)
    }

    /// A boolean switch in the local configuration.
    private func configToggle(_ title: String, key: String, on: Bool) -> some View {
        row(title, value: on ? L("On") : L("Off")) { prefs.configure([key: !on]) }
    }

    /// An order to pick from: the one chosen goes first, the rest keep theirs.
    private func rank(_ title: String, _ items: [(label: String, value: String)], save: @escaping ([String]) -> Void) {
        chooser = Chooser(
            title: title,
            options: items.enumerated().map { ("\($0.offset + 1). \($0.element.label)", $0.element.value) },
            current: items.first?.value ?? ""
        ) { first in save([first] + items.map(\.value).filter { $0 != first }) }
    }

    private var subtitleColours: [(String, String)] {
        [(L("Black"), "#000000"), (L("White"), "#ffffff"), (L("Light grey"), "#d1d1d1"), (L("Yellow"), "#ffff00"),
         (L("Cyan"), "#00ffff"), (L("Green"), "#00ff00")]
    }

    private func channelName(_ value: String) -> String {
        ["stereo": L("Stereo"), "5.1": L("5.1 surround"), "7.1": L("7.1 surround")][value] ?? L("Automatic")
    }

    private func rateName(_ rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))
    }

    private func boostName(_ db: Int) -> String { db == 0 ? L("Off") : L("+%@ dB", String(db)) }

    private func delayName(_ ms: Int) -> String {
        ms == 0 ? L("In sync") : ms > 0 ? L("+%@ ms", String(ms)) : L("−%@ ms", String(-ms))
    }

    private func speakerName(_ value: String) -> String {
        value == "off" ? L("Off") : value == SpatialSpeakerLayout.l714.rawValue ? L("%@ (most Atmos setups)", value) : value
    }

    private func modeName(_ mode: String) -> String {
        switch mode {
        case "Smart": return L("Smart: when the audio isn't in your language")
        case "Always": return L("Always")
        case "OnlyForced": return L("Only forced")
        case "None": return L("Off")
        default: return L("Default")
        }
    }
}

/// The settings' pages, as the web app's settings tabs, in its Watching and App groups.
enum SettingsPage: String, CaseIterable, Identifiable {
    case playback, audio, subtitles, interface, theme, account, data, about

    var id: String { rawValue }
    var watching: Bool { self == .playback || self == .audio || self == .subtitles }

    var name: String {
        switch self {
        case .playback: return L("Playback")
        case .audio: return L("Audio")
        case .subtitles: return L("Subtitles")
        case .interface: return L("Interface")
        case .theme: return L("Theme")
        case .account: return L("Account")
        case .data: return L("Données")
        case .about: return L("About")
        }
    }

    var detail: String {
        switch self {
        case .playback: return L("Next episode, controls and players")
        case .audio: return L("Language and output")
        case .subtitles: return L("Language and how subtitles look")
        case .interface: return L("Language, home, grids and episodes")
        case .theme: return L("Colours and background")
        case .account: return L("Who you are signed in as")
        case .data: return L("Cache bibliothèque et réimport Stremio")
        case .about: return L("Versions and links")
        }
    }

    var icon: String {
        switch self {
        case .playback: return "play.circle"
        case .audio: return "speaker.wave.2"
        case .subtitles: return "captions.bubble"
        case .interface: return "square.grid.2x2"
        case .theme: return "paintpalette"
        case .account: return "person"
        case .data: return "externaldrive"
        case .about: return "info.circle"
        }
    }
}

extension ContainerValues {
    /// A card's help line, which keeps to the row before it without a line between.
    @Entry var settingsNote: Bool = false
}

/// The web app's settings card: nearly black, with a faint edge.
private struct SettingsCardShape: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous)
            .fill(Color(red: 3 / 255, green: 7 / 255, blue: 18 / 255).opacity(0.7))
            .overlay(RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: Theme.px(1)))
    }
}

/// A tab down the side: the open one filled, the focused one lighter, as the web app's on a TV.
private struct SettingsTabStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .foregroundStyle(selected || focused ? Color.white : Theme.gray300)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                        .fill(Color.white.opacity(focused ? 0.2 : selected ? 0.1 : 0))
                )
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

/// A line of subtitle in the chosen style, over a dark picture.
private struct SubtitlePreview: UIViewRepresentable {
    let look: SubtitleLook

    func makeUIView(context: Context) -> SubtitleOverlayView {
        let view = SubtitleOverlayView()
        view.backgroundColor = UIColor(white: 0.12, alpha: 1)
        view.setCues([SubtitleCuePreview.cue])
        view.setTime(1)
        return view
    }

    func updateUIView(_ view: SubtitleOverlayView, context: Context) {
        view.look = look
    }
}

/// The preview's one line, showing for as long as the preview does.
private enum SubtitleCuePreview {
    static let cue = SubtitleCue(id: 0, startTime: 0, endTime: .greatestFiniteMagnitude, body: .text(L("This is how subtitles will look.")))
}

/// Feuille des logs de réimport bibliothèque (session courante ou filtre AppLog).
private struct LibraryReimportLogPanel: View {
    let text: String
    let done: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.px(16)) {
                HStack {
                    Text(L("Logs bibliothèque"))
                        .font(Theme.font(Theme.xl, .semibold))
                    Spacer(minLength: 0)
                    Button(L("Fermer"), action: done)
                        .buttonStyle(SoftPillStyle())
                }
                ScrollView {
                    Text(text.isEmpty ? L("Aucun log Library pour le moment.") : text)
                        .font(.system(size: Theme.px(16), weight: .regular, design: .monospaced))
                        .foregroundStyle(Theme.gray300)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(Theme.px(28))
            .frame(maxWidth: Theme.px(900), maxHeight: Theme.px(520))
            .background(
                RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                    .fill(Color(white: 17 / 255))
            )
        }
        .onExitCommand(perform: done)
    }
}

/// A list of choices over the dimmed page.
private struct ChooserPanel: View {
    let chooser: Chooser
    let done: () -> Void
    @FocusState private var focused: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.px(12)) {
                Text(chooser.title).font(Theme.font(Theme.xl, .semibold)).padding(.horizontal, Theme.px(8))
                ScrollView {
                    VStack(spacing: Theme.px(4)) {
                        ForEach(chooser.options, id: \.value) { option in
                            Button {
                                chooser.choose(option.value)
                                done()
                            } label: {
                                HStack(spacing: Theme.px(10)) {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: Theme.px(13), weight: .semibold))
                                        .opacity(option.value == chooser.current ? 1 : 0)
                                    Text(option.label).font(Theme.font(Theme.base))
                                    Spacer()
                                }
                                .padding(.horizontal, Theme.px(14))
                                .frame(height: Theme.px(44))
                            }
                            .buttonStyle(RowStyle(radius: Theme.px(8)))
                            .focused($focused, equals: option.value)
                        }
                    }
                    .padding(Theme.px(8))
                }
                .scrollClipDisabled()
            }
            .padding(Theme.px(20))
            .frame(width: Theme.px(480))
            .frame(maxHeight: Theme.px(600))
            .background(RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous).fill(Color(white: 17 / 255)))
            .overlay(RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous).stroke(.white.opacity(0.1), lineWidth: Theme.px(1)))
        }
        .foregroundStyle(.white)
        .onAppear { focused = chooser.current }
        .onExitCommand(perform: done)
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

