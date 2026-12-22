import Testing
@testable import EnglobeDCore

@Test func liveChannelDisablesAllStartupWork() {
    let withAuth = LiveStartupPlan.make(
        isChannel: true, isTrailer: false, hasStremioAuth: true, animeUpscaling: true
    )
    #expect(!withAuth.loadShowPicks)
    #expect(!withAuth.loadEpisodeIDs)
    #expect(!withAuth.loadStremioSubtitles)
    #expect(!withAuth.checkAnime)
    #expect(!withAuth.loadExtras)

    let withoutAuth = LiveStartupPlan.make(
        isChannel: true, isTrailer: false, hasStremioAuth: false, animeUpscaling: false
    )
    #expect(withoutAuth == withAuth)
}

@Test func movieKeepsHistoricalStartup() {
    let plan = LiveStartupPlan.make(
        isChannel: false, isTrailer: false, hasStremioAuth: true, animeUpscaling: true
    )
    #expect(plan.loadShowPicks)
    #expect(plan.loadEpisodeIDs)
    #expect(plan.loadStremioSubtitles)
    #expect(plan.checkAnime)
    #expect(plan.loadExtras)
}

@Test func movieWithoutAuthSkipsStremioOnly() {
    let plan = LiveStartupPlan.make(
        isChannel: false, isTrailer: false, hasStremioAuth: false, animeUpscaling: false
    )
    #expect(plan.loadShowPicks)
    #expect(!plan.loadEpisodeIDs)
    #expect(!plan.loadStremioSubtitles)
    #expect(!plan.checkAnime)
    #expect(plan.loadExtras)
}

@Test func trailerKeepsShowPicksOnly() {
    let plan = LiveStartupPlan.make(
        isChannel: false, isTrailer: true, hasStremioAuth: true, animeUpscaling: true
    )
    #expect(plan.loadShowPicks)
    #expect(!plan.loadEpisodeIDs)
    #expect(!plan.loadStremioSubtitles)
    #expect(!plan.checkAnime)
    #expect(!plan.loadExtras)
}

@Test func youtubeVideoKeepsExtrasOnlyForUpNext() {
    // Link player YouTube : seuls les extras (recommandations « up next »),
    // sans ShowPicks / bibliothèque / sous-titres addons / anime.
    let plan = LiveStartupPlan.make(
        isChannel: false,
        isTrailer: false,
        hasStremioAuth: true,
        animeUpscaling: true,
        isYouTubeVideo: true
    )
    #expect(plan == LiveStartupPlan(
        loadShowPicks: false,
        loadEpisodeIDs: false,
        loadStremioSubtitles: false,
        checkAnime: false,
        loadExtras: true
    ))
}

@Test func youtubeTrailerDisablesAllStartupWork() {
    let plan = LiveStartupPlan.make(
        isChannel: false,
        isTrailer: true,
        hasStremioAuth: true,
        animeUpscaling: true,
        isYouTubeVideo: true
    )
    #expect(plan == LiveStartupPlan(
        loadShowPicks: false,
        loadEpisodeIDs: false,
        loadStremioSubtitles: false,
        checkAnime: false,
        loadExtras: false
    ))
}

@Test func musicPlaybackKeepsExtrasOnlyForQueue() {
    // YouTube Music : la file d'attente alimente le « up next » (loadExtras),
    // sans IntroDB / sous-titres addons / bibliothèque Stremio.
    let plan = LiveStartupPlan.make(
        isChannel: false,
        isTrailer: false,
        hasStremioAuth: true,
        animeUpscaling: true,
        isYouTubeVideo: true,
        isMusicPlayback: true
    )
    #expect(plan == LiveStartupPlan(
        loadShowPicks: false,
        loadEpisodeIDs: false,
        loadStremioSubtitles: false,
        checkAnime: false,
        loadExtras: true
    ))
}

@Test func musicPlaybackWithoutYouTubeFlagStillKeepsExtrasOnly() {
    let plan = LiveStartupPlan.make(
        isChannel: false,
        isTrailer: false,
        hasStremioAuth: false,
        animeUpscaling: false,
        isMusicPlayback: true
    )
    #expect(plan.loadExtras)
    #expect(!plan.loadShowPicks)
    #expect(!plan.loadEpisodeIDs)
    #expect(!plan.loadStremioSubtitles)
    #expect(!plan.checkAnime)
}

@Test func youtubeLinkPlayerKeepsExtrasForUpNext() {
    // Le link player YouTube alimente désormais le « up next » (recommandations).
    let plan = LiveStartupPlan.make(
        isChannel: false,
        isTrailer: false,
        hasStremioAuth: true,
        animeUpscaling: true,
        isYouTubeVideo: true,
        isMusicPlayback: false
    )
    #expect(plan.loadExtras)
    #expect(!plan.loadShowPicks)
    #expect(!plan.loadEpisodeIDs)
    #expect(!plan.loadStremioSubtitles)
    #expect(!plan.checkAnime)
}
