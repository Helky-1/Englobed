import Foundation
import IPTVKit
import TwitchKit
import YouTubeKit
import YouTubeMusicKit

struct PlayRequest: Identifiable {
    let id = UUID()
    let item: Item
    var source: MediaSource
    let playSessionId: String?
    var startMs: Double?
    /// Trailer : ne met pas à jour la progression Stremio du titre.
    var isTrailer = false
    /// YouTube reste identifiable même quand un trailer garde l’item Stremio pour ses métadonnées.
    var youtubeVideoID: YouTubeVideoID? = nil
    /// Lecture YouTube Music : la file d’attente musicale alimente le « up next »
    /// (LiveStartupPlan garde loadExtras, sans IntroDB ni bibliothèque Stremio).
    var isMusicPlayback = false
    /// File d’attente optionnelle (épisodes suivants).
    var queue: [Item] = []
    var youTubeQueueHistory: [Item] = []
    var musicOriginalQueueIDs: [String]? = nil
    var radio: YouTubeMusicRadioState? = nil
    /// Audio languages in place of the account's, as a trailer's own language stands in for Original.
    var audioLanguages: [String]?
    /// Master HLS Twitch (pour Auto) et ladder de qualités.
    var twitchMasterURL: URL? = nil
    var twitchQualities: [TwitchStreamQuality] = []
    var twitchQualityID: String? = nil
    /// Usher / CDN officiel : pubs stitchées possibles → moniteur anti-pub.
    var twitchMayContainAds = false
    /// Media playlist sondé pour les marqueurs pub (variante concrète, pas le master Auto).
    var twitchAdMonitorURL: URL? = nil
    /// Mode VOD-delay : rester ~N secondes derrière le live edge (anti-pub).
    var twitchVodDelaySeconds: Double? = nil
    var rememberYouTubeRecent = false
    var recordYouTubeHistory = false
    var youtubeCaptionTracks: [YouTubeCaptionTrack] = []
    var youtubeChannelID: String?
    var youtubeChannelName: String?
    var youtubeQualityOptions: [YouTubeQualityOption] = []
    var youtubeSelectedQualityID: String? = nil
    var youtubeMaximumHeight: Int? = nil
    var youtubeClientName: String = ""
    var youtubeResolutionID: UUID? = nil
    var youtubeStreamKind: YouTubeStreamKind? = nil
    var youtubeUsesLocalManifest = false
    var iptvPlaybackOwner: IPTVPlaybackLease.Owner? = nil
    var iptvLiveFormat: IPTVStreamFormat? = nil

    var resolvedYouTubeVideoID: YouTubeVideoID? { youtubeVideoID ?? item.youtubeVideoID }
    var isYouTubePlayback: Bool { resolvedYouTubeVideoID != nil }
    var usesYouTubeLocalActivity: Bool { rememberYouTubeRecent || recordYouTubeHistory }
}
