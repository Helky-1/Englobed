import Foundation

/// Clés UserDefaults typées — **mêmes chaînes** qu’avant (aucune migration de données).
enum PrefKey: String, Sendable {
    // MARK: Device (Preferences)

    case audioChannels = "audio.channels"
    case dialogueBoost = "audio.dialogueBoost"
    case nightMode = "audio.nightMode"
    case audioDelayMs = "audio.delayMs"
    case audioSpeakers = "audio.speakers"
    case holdRate = "controls.holdRate"
    case seekPreviews = "controls.thumbnails"
    case seekStep = "controls.seekStep"
    case showTimeLeft = "controls.timeLeft"
    case showClock = "controls.clock"
    case showOnPauseAndSkip = "controls.showOnPauseAndSkip"
    case tvNavigation = "interface.tvNavigation"
    case cardPreviews = "interface.cardPreviews"
    case cardTrailers = "interface.cardTrailers"
    case trailerSound = "interface.trailerSound"
    case interfaceLanguage = "interface.language"
    case liveMatchFrameRate = "live.matchFrameRate"
    case liveMatchDynamicRange = "live.matchDynamicRange"
    case twitchAdProtection = "twitch.adProtection"
    case preventAccidentalExit = "app.preventAccidentalExit"
    case animeUpscaling = "video.animeUpscaling"
    case startPage = "app.startPage"
    case youtubeAutoplayNext = "youtube.autoplayNext"
    case youtubeMaxRecents = "youtube.maxRecents"
    case youtubePreferredQuality = "youtube.preferredQuality"
    case youtubeLiveCaptions = "youtube.liveCaptions"
    case youtubeMusicAutoplayNext = "youtubeMusic.autoplayNext"
    case youtubeMusicLyrics = "youtubeMusic.lyrics"
    case youtubeMusicBackgroundAudio = "youtubeMusic.backgroundAudio"
    case youtubeMusicMaxHistory = "youtubeMusic.maxHistory"
    case youtubeLocalDataMigrated = "youtube.localData.migrated.v1"
    case youtubeLocalDataMigratedV2 = "youtube.localData.migrated.v2"
    case youtubeLocalDataMigratedV3 = "youtube.localData.migrated.v3"
    case youtubeLocalDataMigratedV4 = "youtube.localData.migrated.v4"
    case youtubeLocalDataMigratedV5 = "youtube.localData.migrated.v5"
    case youtubeLocalDataMigratedV6 = "youtube.localData.migrated.v6"
    case youtubeLocalDataMigratedV7 = "youtube.localData.migrated.v7"
    case youtubeLocalDataMigratedV8 = "youtube.localData.migrated.v8"
    case youtubeLocalDataMigratedV9 = "youtube.localData.migrated.v9"

    // MARK: Live / shell

    case liveView = "live.view"
    case liveGuideHours = "live.guideHours"
    case liveGroup = "live.group"
    case liveLastChannel = "live.lastChannel"
    case liveRecent = "live.recent"
    case liveZapHistory = "live.zapHistory"
    case liveCategoryMenuHidden = "live.categoryMenuHidden"
    case shellRailFocus = "shell.railFocus"
    case shellCurrentPlace = "shell.currentPlace"

    // MARK: Playback / library locale

    case playbackLastVersions = "playback.lastVersions"
    case playbackLastReleases = "playback.lastReleases"
    case englobedPrefsCustom = "englobed.prefs.custom"
    case englobedPrefsConfiguration = "englobed.prefs.configuration"
    case englobedShowPicks = "englobed.showPicks"
    case accountAskWho = "account.askWho"
    case iptvProvidersMigrated = "iptv.providers.migrated.v1"
}

/// Accès UserDefaults centralisé (clés `PrefKey`). Utilisé par `Preferences` et les helpers hors UI.
enum PrefStorage {
    private static var ud: UserDefaults { .standard }

    static func string(_ key: PrefKey) -> String? { ud.string(forKey: key.rawValue) }
    static func bool(_ key: PrefKey) -> Bool { ud.bool(forKey: key.rawValue) }
    static func integer(_ key: PrefKey) -> Int { ud.integer(forKey: key.rawValue) }
    static func object(_ key: PrefKey) -> Any? { ud.object(forKey: key.rawValue) }
    static func stringArray(_ key: PrefKey) -> [String]? { ud.stringArray(forKey: key.rawValue) }
    static func dictionary(_ key: PrefKey) -> [String: Any]? { ud.dictionary(forKey: key.rawValue) }
    static func data(_ key: PrefKey) -> Data? { ud.data(forKey: key.rawValue) }

    static func set(_ value: Any?, for key: PrefKey) {
        ud.set(value, forKey: key.rawValue)
    }

    static func stringDictionary(_ key: PrefKey) -> [String: String] {
        (dictionary(key) as? [String: String]) ?? [:]
    }
}

extension Preferences {
    /// Lecture typée hors instance (Theme, IPTVStore, helpers) — pas dans un `body` SwiftUI.
    nonisolated static func string(_ key: PrefKey) -> String? { PrefStorage.string(key) }
    nonisolated static func bool(_ key: PrefKey) -> Bool { PrefStorage.bool(key) }
    nonisolated static func integer(_ key: PrefKey) -> Int { PrefStorage.integer(key) }
    nonisolated static func object(_ key: PrefKey) -> Any? { PrefStorage.object(key) }
    nonisolated static func stringArray(_ key: PrefKey) -> [String]? { PrefStorage.stringArray(key) }
    nonisolated static func dictionary(_ key: PrefKey) -> [String: Any]? { PrefStorage.dictionary(key) }
    nonisolated static func data(_ key: PrefKey) -> Data? { PrefStorage.data(key) }
    nonisolated static func set(_ value: Any?, for key: PrefKey) { PrefStorage.set(value, for: key) }
    nonisolated static func stringDictionary(_ key: PrefKey) -> [String: String] { PrefStorage.stringDictionary(key) }
}
