import EnglobeDCore

extension PlayerModel {
    var canConfigureAnimeUpscaling: Bool {
        startupPlan.checkAnime && !isLive
    }

    var isAnimeDetected: Bool {
        guard canConfigureAnimeUpscaling else { return false }
        return request.item.animeClassification(manualOverride: nil).isAnime
    }

    var animeUpscalingRequested: Bool {
        AnimeUpscalingPolicy.isEnabled(
            globalSetting: animeUpscaling,
            manualOverride: animeUpscalingOverride,
            classification: request.item.animeClassification(manualOverride: animeUpscalingOverride),
            eligible: canConfigureAnimeUpscaling
        )
    }

    func setAnimeUpscalingOverride(_ value: Bool?) {
        animeUpscalingOverride = value
    }
}
