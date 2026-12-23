import Foundation
import YouTubeKit

let appYouTubeInnerTubeLocaleProvider: YouTubeInnerTubeLocaleProvider = {
    YouTubeInnerTubeLocalePolicy.make(
        appLanguage: AppLanguage.resolve(Preferences.string(.interfaceLanguage) ?? "fr"),
        deviceRegion: Locale.autoupdatingCurrent.region?.identifier,
        systemLanguage: Locale.preferredLanguages.first
    )
}
