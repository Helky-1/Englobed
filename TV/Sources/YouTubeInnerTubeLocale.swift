import Foundation
import YouTubeKit

let appYouTubeInnerTubeLocaleProvider: YouTubeInnerTubeLocaleProvider = {
    YouTubeInnerTubeLocalePolicy.make(
        appLanguage: AppLanguage.current,
        deviceRegion: Locale.autoupdatingCurrent.region?.identifier,
        systemLanguage: Locale.preferredLanguages.first
    )
}
