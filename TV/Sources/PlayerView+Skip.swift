import AetherEngineFeatures
import AVKit
import Combine
import EnglobeDCore
import StremioKit
import SwiftUI
import TwitchKit
import UIKit
import YouTubeKit
import YouTubeMusicKit
// MARK: - Skip / chapters / extras

extension PlayerModel {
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
    func loadExtras() async {
        guard !isLive, !request.isTrailer else { return }
        // Paroles du titre musical (LrcLib) — en parallèle, sans retarder le
        // « up next » ; le bouton du chrome apparaît quand elles arrivent.
        if YouTubeMusicPlaybackPolicy.shouldFetchLyrics(
            isMusicPlayback: request.isMusicPlayback,
            isEnabled: musicLyricsEnabled
        ), !Task.isCancelled {
            lyricsTask?.cancel()
            lyricsTask = Task { [weak self] in await self?.loadLyrics() }
        }
        let sponsorBlockCategories = sponsorBlockModes.enabledCategories
        if request.isYouTubePlayback, !request.isMusicPlayback, !sponsorBlockCategories.isEmpty,
           let videoID = request.resolvedYouTubeVideoID {
            sponsorBlockTask?.cancel()
            sponsorBlockTask = Task { [weak self] in
                await self?.loadSponsorBlockSegments(for: videoID, categories: sponsorBlockCategories)
            }
        }
        if rules.introDB, !request.isYouTubePlayback {
            let duration = self.duration > 0 ? self.duration : nil
            serverSegments = await IntroDB.segments(for: request.item, duration: duration)
            guard !Task.isCancelled else { return }
            combineSegments()
        }
        // From a playlist, its next title plays on, in place of a show's next episode.
        let queuedNext = request.queue.first { $0.playable && $0.locationType != "Virtual" }
        if let queuedNext {
            nextEpisode = queuedNext
            if !request.isYouTubePlayback || request.isMusicPlayback {
                mergeChapters()
                return
            }
        }
        if request.isYouTubePlayback {
            // Up next YouTube : recommandations de la vidéo courante (link player).
            // La file musicale est passée par request.queue ci-dessus.
            if !request.isMusicPlayback {
                let recommendations = await YouTubeUpNext.fetch(for: request)
                youTubeUpNext = recommendations
                nextEpisode = queuedNext ?? recommendations.first
            }
            guard !Task.isCancelled else { return }
            mergeChapters()
            return
        }
        if let resolveNextEpisode {
            nextEpisode = await resolveNextEpisode()
        }
        guard !Task.isCancelled else { return }
        mergeChapters()
    }

    func loadSponsorBlockSegments(
        for videoID: YouTubeVideoID,
        categories: Set<SponsorBlockCategory>
    ) async {
        let requestID = request.id
        let segments = await Self.sponsorBlockClient.segments(
            for: videoID,
            categories: categories
        )
        guard !Task.isCancelled,
              request.id == requestID,
              request.resolvedYouTubeVideoID == videoID else { return }
        sponsorBlockSegments = segments
        sponsorBlockOffer = nil
        refreshSkipCursor()
    }

    /// Paroles du titre musical via LrcLib (métadonnées de l'item : titre,
    /// artistes, album, durée). Sans paroles, le bouton du chrome reste masqué.
    func loadLyrics() async {
        guard !Task.isCancelled else { return }
        let ticket = lyricsGeneration.next()
        lyrics = []
        unadjustedLyrics = nil
        lyricsOffset = 0
        isLoadingLyrics = false
        lyricsLoadFinished = false
        guard YouTubeMusicPlaybackPolicy.shouldFetchLyrics(
            isMusicPlayback: request.isMusicPlayback,
            isEnabled: musicLyricsEnabled
        ) else {
            lyrics = []
            lyricsLoadFinished = true
            return
        }
        isLoadingLyrics = true
        defer {
            if lyricsGeneration.accepts(ticket, isCancelled: false) {
                isLoadingLyrics = false
                if !Task.isCancelled {
                    lyricsLoadFinished = true
                }
            }
        }
        let item = request.item
        let track = (item.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !track.isEmpty else { return }
        let artist = (item.seriesName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let album = item.overview
        let duration = item.runTimeTicks.map { Int($0 / 10_000_000) }
        do {
            let found = try await Self.lyricsClient.lyrics(
                track: track,
                artist: artist,
                album: album,
                durationSeconds: duration
            )
            guard lyricsGeneration.accepts(ticket, isCancelled: Task.isCancelled) else { return }
            unadjustedLyrics = found
            lyrics = found?.adjusted(offset: lyricsOffset).lines ?? []
        } catch is CancellationError {
            return
        } catch let error as MusicError where error == .cancelled {
            return
        } catch {
            AppLog.warn("music", "lyrics failed: \(error.localizedDescription)")
        }
    }

    func adjustLyricsOffset(by delta: TimeInterval) {
        lyricsOffset = MusicLyricsOffsetPolicy.clamped(lyricsOffset + delta)
        lyrics = unadjustedLyrics?.adjusted(offset: lyricsOffset).lines ?? []
    }

    /// Prefetch IntroDB de l’épisode suivant une fois la lecture au-delà de 70 %.
    func maybePrefetchNextIntro() {
        guard !didPrefetchNextIntro, !isLive, startupPlan.loadExtras, rules.introDB, duration > 0,
              !request.isYouTubePlayback else { return }
        guard position / duration >= 0.7 else { return }
        didPrefetchNextIntro = true
        IntroDB.prefetchNext(nextEpisode)
    }

    /// Skip autorisé pour le curseur milestone (miroir des gardes chrome, sans prefs UI).
    var skipCursorAllowed: Bool {
        !isLive
            && !request.item.isTwitchStream
            && !waiting
            && started
            && failure == nil
            && !isScrubbing
    }

    /// Recalcule segment skip + up-next seulement quand le résultat change.
    func refreshSkipCursor() {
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
        refreshSponsorBlockSkip()
    }

    private func refreshSponsorBlockSkip() {
        guard !sponsorBlockModes.enabledCategories.isEmpty,
              request.isYouTubePlayback,
              !request.isMusicPlayback,
              !request.isTrailer,
              !isLive,
              started,
              !waiting,
              failure == nil,
              !isScrubbing,
              duration.isFinite,
              duration > 0 else {
            sponsorBlockOffer = nil
            return
        }
        let reclaimed = SponsorBlockSkipPolicy.reclaimConsumed(
            position: rawPosition,
            segments: sponsorBlockSegments,
            consumed: consumedSponsorBlockSegmentIDs
        )
        if reclaimed != consumedSponsorBlockSegmentIDs {
            consumedSponsorBlockSegmentIDs = reclaimed
        }
        if let offer = sponsorBlockOffer,
           rawPosition < offer.start || rawPosition >= offer.end {
            if rawPosition >= offer.end {
                SponsorBlockSkipPolicy.consume(offer, consumed: &consumedSponsorBlockSegmentIDs)
            }
            sponsorBlockOffer = nil
        }
        let segments = sponsorBlockSegments.filter { segment in
            !consumedSponsorBlockSegmentIDs.contains(SponsorBlockSkipPolicy.identifier(for: segment))
        }
        let decision = SponsorBlockPolicy.evaluate(
            position: rawPosition,
            duration: duration,
            segments: segments,
            modes: sponsorBlockModes.modes,
            isSeekInProgress: isScrubbing
        )
        switch decision {
        case .none:
            break
        case .showToast(let segment):
            if sponsorBlockOffer != segment {
                sponsorBlockOffer = segment
            }
        case .skip(let segment):
            skipSponsorBlock(segment)
        }
    }

    func skipSponsorBlock(_ segment: SponsorBlockSegment) {
        guard SponsorBlockSkipPolicy.consume(segment, consumed: &consumedSponsorBlockSegmentIDs) else {
            if sponsorBlockOffer == segment { sponsorBlockOffer = nil }
            return
        }
        sponsorBlockOffer = nil
        sponsorBlockSkipNoticeCategory = segment.category
        sponsorBlockSkipNoticeID = UUID()
        seek(to: segment.end)
    }

    func dismissSponsorBlockOffer(_ segment: SponsorBlockSegment) {
        guard sponsorBlockOffer == segment else { return }
        SponsorBlockSkipPolicy.consume(segment, consumed: &consumedSponsorBlockSegmentIDs)
        sponsorBlockOffer = nil
    }

    var usesYouTubeUpNext: Bool {
        YouTubePlaybackPolicy.usesUpNextList(
            isYouTubePlayback: request.isYouTubePlayback,
            isMusicPlayback: request.isMusicPlayback
        )
    }

    var upNextPromptEnabled: Bool {
        YouTubePlaybackPolicy.promptEnabled(
            isYouTubePlayback: request.isYouTubePlayback,
            isMusicPlayback: request.isMusicPlayback,
            nextPrompt: nextPrompt,
            musicAutoplay: musicAutoplayEnabled
        )
    }

    func computeUpNextEligible(at position: Double) -> Bool {
        guard started, nextEpisode != nil, duration >= 40, upNextPromptEnabled else { return false }
        let threshold: Double
        if !request.isYouTubePlayback, !usesYouTubeUpNext, nextPrompt == "credits",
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
        introDBOfferLifecycle = IntroDBOfferLifecycle()
        consumedSegmentIDs = []
        activeSkipSegment = nil
        upNextEligible = false
        sponsorBlockTask?.cancel()
        sponsorBlockTask = nil
        sponsorBlockSegments = []
        consumedSponsorBlockSegmentIDs = []
        sponsorBlockOffer = nil
        sponsorBlockSkipNoticeID = nil
        sponsorBlockSkipNoticeCategory = nil
        refreshSkipCursor()
    }

    /// Cible scrub courante (nil hors scrub) — lit `scrubState`, pas le modèle entier.
    var scrubTarget: Double? { scrubState.target }

    /// Vignette scrub — hors chrome ; lire via `scrubState`.
    var preview: CGImage? { scrubState.preview }

    var scrubSpeed: Int { scrubState.speed }

    /// The file's chapters where it has them, else the server's (as the web app uses them since v0.15.0).
    func mergeChapters() {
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

    func trickplayPicture(at seconds: Double) async -> CGImage? { nil }

    /// Priorité IntroDB, fallback chapitres (si activés), dédoublonnage ±5 s.
    func combineSegments() {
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

    func serverStreams() -> [MediaStream] {
        (request.source.mediaStreams ?? []).filter { stream in
            stream.type == "Subtitle" && stream.isExternal == true
                && stream.deliveryUrl.flatMap({ URL(string: $0) })?.scheme != nil
        }
    }

    func serverSubtitles() -> [ExternalSubtitleTrack] {
        let subtitles = serverStreams().compactMap { stream -> ExternalSubtitleTrack? in
            guard let address = stream.deliveryUrl, let url = URL(string: address), url.scheme != nil else { return nil }
            return ExternalSubtitleTrack(
                url: url,
                name: stream.displayTitle ?? stream.title,
                language: stream.language,
                isForced: stream.isForced ?? false,
                httpHeaders: [:]
            )
        }
        guard request.isYouTubePlayback, !request.isMusicPlayback, !request.isTrailer, !isLive else {
            return subtitles
        }
        return subtitles + request.youtubeCaptionTracks.compactMap { track in
            guard let url = track.webVTTURL else { return nil }
            return ExternalSubtitleTrack(
                url: url,
                name: youtubeCaptionName(track),
                language: track.languageCode,
                httpHeaders: request.source.requiredHttpHeaders,
                formatHint: "vtt"
            )
        }
    }

    func youtubeCaptionName(_ track: YouTubeCaptionTrack) -> String {
        var labels = [track.name]
        if track.isAutomatic { labels.append(L("Auto")) }
        if track.isTranslation { labels.append(L("Translated")) }
        return labels.joined(separator: " — ")
    }

    static var window: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
    }

    func setPaused(_ value: Bool) {
        paused = value
    }

    func togglePause() {
        if !paused {
            emitProgress(immediate: true)
        }
        engine.togglePlayPause()
    }

    /// Pose les critères HDMI pour le live (frame rate / plage). Sticky session : une seule
    /// écriture par entrée lecteur — les zaps suivants ne renégocient plus (pas de logo HDR).
    func matchLiveDisplay() {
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
}
