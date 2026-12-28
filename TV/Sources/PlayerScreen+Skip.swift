import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
// MARK: - Skip / up next

extension PlayerChrome {
    // MARK: Skipping and the next episode

    /// Someone's there: the run of episodes played on by themselves starts over.
    func input() { UnattendedPlays.count = 0 }

    /// Pas de skip pendant pubs/chargement, live IPTV / Twitch.
    var skipAllowed: Bool {
        !model.isLive
            && !isTwitchPlayback
            && !model.waiting
            && model.started
            && model.failure == nil
            && !model.isScrubbing
    }

    func introID(_ segment: MediaSegment) -> String {
        IntroDBSegment(type: segment.type, start: segment.start, end: segment.end).id
    }

    /// Credits that end the episode, which the next episode's offer takes over from.
    func endsEpisode(_ segment: MediaSegment) -> Bool {
        IntroDBSkipLogic.endsEpisode(
            IntroDBSegment(type: segment.type, start: segment.start, end: segment.end),
            duration: model.duration
        )
    }

    /// Offre up-next active (seuil calculé dans `PlayerModel`, pas à chaque tick chrome).
    var upNextDue: Bool { model.upNextEligible }
    var upNextShown: Bool { upNextDue && !upNextDismissed && !askingStill && !playingOn && finding == nil }
    var autoplayNext: Bool {
        YouTubePlaybackPolicy.autoplayEnabled(
            isYouTubePlayback: model.request.isYouTubePlayback,
            isMusicPlayback: model.request.isMusicPlayback,
            youTubeAutoplay: prefs.autoplayYouTubeNext,
            musicAutoplay: prefs.youtubeMusicAutoplayNext,
            defaultAutoplay: prefs.autoplayNext
        )
    }
    var automaticNextItem: Item? {
        if model.usesYouTubeUpNext, !model.isLive {
            return model.youTubeUpNextRail.first
        }
        return model.nextEpisode
    }

    var hasAutomaticNextItem: Bool { automaticNextItem != nil }

    var counting: Bool {
        upNextShown && autoplayNext && !model.paused && hasAutomaticNextItem
    }

    var isUpNextFocused: Bool {
        guard let focus else { return false }
        switch focus {
        case .next, .nextItem, .cancelAutoplay: return true
        default: return false
        }
    }

    var skipShown: Bool {
        guard skipAllowed, let offer, model.activeSkipSegment?.id == offer.id else { return false }
        // The next episode's offer stands in for skipping the credits.
        if offer.type == "Outro" && endsEpisode(offer) && upNextDue && !upNextDismissed { return false }
        // Visible tant que offerFresh (max 10 s) ou contrôles affichés.
        return shown || offerFresh
    }

    var sponsorBlockSkipShown: Bool {
        guard skipAllowed, panel == nil, !askingStill, !upNextShown,
              model.sponsorBlockOffer != nil else { return false }
        return shown || sponsorBlockOfferFresh
    }

    func skipSponsorBlock(_ segment: SponsorBlockSegment) {
        input()
        sponsorBlockOfferFresh = false
        model.skipSponsorBlock(segment)
        wake()
    }

    func showSponsorBlockSkipNotice() {
        if let category = model.sponsorBlockSkipNoticeCategory {
            show(youTubeSponsorBlockSkippedLabel(category))
        } else {
            show(L("Skipped"))
        }
    }

    /// A segment starting: skipped where the settings say, else offered as a button.
    func enter(_ segment: MediaSegment?) {
        freshTask?.cancel()
        offerFresh = false
        // Segment quitté sans skip → consommé (ne réapparaît pas en avançant).
        if let previous = offer, segment.map(introID) != introID(previous) {
            model.consumeSkipSegment(introID(previous))
        }
        offer = nil
        guard skipAllowed, let segment else { return }
        let sid = introID(segment)
        switch prefs.segmentAction(segment.type) {
        case "skip":
            // Intro never auto-skips (prefs.segmentAction already remaps); keep as safety net.
            if segment.type == "Intro" {
                presentOffer(segment)
                return
            }
            // Credits before the next episode's offer are left to it (pas de double déclenchement).
            if segment.type == "Outro" && endsEpisode(segment),
               model.nextEpisode != nil, model.upNextPromptEnabled {
                model.consumeSkipSegment(sid)
                return
            }
            model.consumeSkipSegment(sid)
            let target = IntroDBSkipLogic.seekTarget(end: segment.end, duration: model.duration)
            model.seek(to: target)
            show(skippedLabel(segment.type))
            if (segment.type == "Outro" || segment.type == "Preview"), endsEpisode(segment) {
                // Seek seul : pas de tick 2 s — pousser ≥90 % tout de suite pour la coche « vu ».
                model.emitProgress(immediate: true)
                return
            }
        case "ask":
            presentOffer(segment)
        default:
            // "none" : marque consommé pour ne pas réévaluer en boucle.
            model.consumeSkipSegment(sid)
        }
    }

    func presentOffer(_ segment: MediaSegment) {
        offer = segment
        offerFresh = true
        let sid = introID(segment)
        freshTask = Task {
            try? await Task.sleep(for: .seconds(IntroDBSkipLogic.offerTimeoutSeconds))
            guard !Task.isCancelled else { return }
            offerFresh = false
            // Timeout 10 s sans usage → consommé (ne réapparaît pas).
            if offer.map(introID) == sid {
                model.consumeSkipSegment(sid)
                offer = nil
            }
        }
    }

    func skip(_ segment: MediaSegment) {
        input()
        offer = nil
        freshTask?.cancel()
        model.consumeSkipSegment(introID(segment))
        let target = IntroDBSkipLogic.seekTarget(end: segment.end, duration: model.duration)
        model.seek(to: target)
        wake()
        if (segment.type == "Outro" || segment.type == "Preview"), endsEpisode(segment) {
            // Seek sans tick : flush bibliothèque (≥ seuil vu) avant finished / dismiss fiche.
            model.emitProgress(immediate: true)
        }
    }

    func show(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { notice = nil }
        }
    }

    func skipLabel(_ type: String) -> String {
        ["Intro": L("Skip intro"), "Recap": L("Skip recap"), "Outro": L("Skip credits"), "Preview": L("Skip preview"),
         "Commercial": L("Skip ad")][type] ?? L("Skip")
    }

    func skippedLabel(_ type: String) -> String {
        ["Intro": L("Skipped intro"), "Recap": L("Skipped recap"), "Outro": L("Skipped credits"), "Preview": L("Skipped preview"),
         "Commercial": L("Skipped ad")][type] ?? L("Skipped")
    }

    /// Ferme vers la fiche série après la fin d’un épisode (remplace la pile, pas d’empilement).
    func returnToSeriesDetail() {
        let item = model.request.item
        guard item.isEpisode else { return }
        let seriesId = item.seriesId ?? StremioMeta.seriesID(fromEpisodeID: item.stremioID)
        guard !seriesId.isEmpty else { return }
        DetailArrival.focusNextEpisode = true
        openRootRoute(.item(Item(id: seriesId, name: item.seriesName, type: "Series")))
    }

    /// Moves on to the next episode; by itself, after a run of them, it asks first.
    func playOn(auto: Bool, item: Item? = nil) {
        guard !playingOn else { return }
        guard let next = item ?? automaticNextItem else {
            returnToSeriesDetail()
            return close()
        }
        if auto, !model.request.isYouTubePlayback {
            let limit = prefs.stillWatching
            if limit > 0 && UnattendedPlays.count + 1 >= limit {
                askingStill = true
                if !model.paused && !model.finished { model.togglePause() }
                return
            }
            UnattendedPlays.count += 1
        } else {
            input()
        }
        playingOn = true
        playNext(next)
    }

    func upNextCard(_ next: Item) -> some View {
        HStack(spacing: EnglobedTheme.Design.space24) {
            if let url = ArtURL.still(next, height: 512) {
                RefonteArtworkView(
                    url: url,
                    systemImage: "play.rectangle",
                    targetSize: CGSize(width: 320, height: 180)
                )
                .frame(width: 320, height: 180)
                .clipShape(.rect(cornerRadius: EnglobedTheme.Design.thumbnailRadius))
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                Text(model.request.queue.isEmpty && !model.request.isYouTubePlayback ? L("Next episode") : L("Up next"))
                    .font(EnglobedTheme.Design.font(.caption1, .medium))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                Text(next.displayTitle)
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                PlayerCapsuleButton(
                    label: counting ? L("Playing in %@s", "\(max(1, Int(countdownLeft.rounded(.up))))") : L("Play next"),
                    systemImage: "play.fill",
                    prominent: true,
                    action: { playOn(auto: false) }
                )
                .focused($focus, equals: .next)
                .monospacedDigit()
            }
        }
        .padding(EnglobedTheme.Design.space24)
        .frame(maxWidth: 760, alignment: .leading)
        .background(EnglobedTheme.Design.opaqueSurface, in: .rect(cornerRadius: EnglobedTheme.Design.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
        .transition(.opacity)
    }

    var hasYouTubeUpNextContent: Bool {
        !model.youTubeUpNextRail.isEmpty
    }

    var usesRoadmapYouTubeUpNext: Bool {
        guard !model.request.isTrailer else { return false }
        return YouTubePlaybackPolicy.usesRoadmapUpNext(
            isYouTubePlayback: model.request.isYouTubePlayback,
            isMusicPlayback: model.request.isMusicPlayback,
            isLive: model.isLive,
            legacyPlayer: prefs.youtubeLegacyPlayer
        )
    }

    var isRoadmapYouTubeUpNextFocused: Bool {
        usesRoadmapYouTubeUpNext && isUpNextFocused
    }

    func cancelAutoplay() {
        upNextDismissed = true
        countdownLeft = prefs.nextCountdown
        if isUpNextFocused || !shown {
            focus = shown ? .play : .surface
        }
    }

    var youTubeUpNextCard: some View {
        if prefs.youtubeLegacyPlayer {
            legacyYouTubeUpNextCard
        } else {
            YouTubePlayerUpNextRail(
                items: model.youTubeUpNextRail,
                counting: counting,
                countdownLeft: countdownLeft,
                focus: $focus,
                play: { playOn(auto: false, item: $0) },
                playNext: { enqueueYouTubeItem($0, insertion: .playNext) },
                addToQueue: { enqueueYouTubeItem($0, insertion: .append) },
                cancel: cancelAutoplay
            )
        }
    }

    func enqueueYouTubeItem(_ item: Item, insertion: YouTubeQueueInsertion) {
        input()
        guard model.enqueueYouTube(item, insertion: insertion) else { return }
        show(model.youTubeQueueNotice(for: insertion))
    }

    var legacyYouTubeUpNextCard: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("Up next"))
                .font(Theme.font(Theme.lg, .semibold))
            ForEach(Array(model.youTubeUpNextRail.prefix(5).enumerated()), id: \.element.id) { index, item in
                Button { playOn(auto: false, item: item) } label: {
                    HStack(spacing: Theme.px(12)) {
                        if let url = ArtURL.still(item, height: 144) {
                            RemoteImage(url: url)
                                .frame(width: Theme.px(128), height: Theme.px(72))
                                .clipShape(.rect(cornerRadius: Theme.px(8)))
                        }
                        VStack(alignment: .leading, spacing: Theme.px(4)) {
                            Text(item.displayTitle)
                                .font(Theme.font(Theme.base, .semibold))
                                .lineLimit(2)
                            if let channel = item.overview, !channel.isEmpty {
                                Text(channel)
                                    .font(Theme.font(Theme.sm))
                                    .foregroundStyle(Theme.gray400)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: Theme.px(8))
                        if let ticks = item.runTimeTicks, ticks > 0 {
                            Text(PlayButtonInfoBuilder.clock(Double(ticks) / 10_000))
                                .font(Theme.font(Theme.xs, .medium))
                                .foregroundStyle(Theme.gray400)
                                .monospacedDigit()
                        }
                        if index == 0, counting {
                            Text(L("Playing in %@s", "\(max(1, Int(countdownLeft.rounded(.up))))"))
                                .font(Theme.font(Theme.xs, .medium))
                                .monospacedDigit()
                        } else {
                            Image(systemName: "play.fill")
                                .font(Theme.symbol(16))
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(Theme.px(8))
                    .frame(maxWidth: Theme.px(520), alignment: .leading)
                }
                .buttonStyle(SoftPillStyle(selected: index == 0))
                .focused($focus, equals: index == 0 ? PlayerFocus.next : PlayerFocus.nextItem(item.id))
            }
        }
        .padding(Theme.px(14))
        .background(Color(white: 17 / 255).opacity(0.95), in: .rect(cornerRadius: Theme.px(14)))
        .overlay { RoundedRectangle(cornerRadius: Theme.px(14)).stroke(.white.opacity(0.1), lineWidth: Theme.px(1)) }
        .transition(.opacity)
    }

    var stillWatchingCard: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            Text(L("Are you still watching?"))
                .font(EnglobedTheme.Design.font(.headline, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            HStack(spacing: EnglobedTheme.Design.space16) {
                PlayerCapsuleButton(
                    label: L("Keep watching"),
                    prominent: true,
                    action: {
                        askingStill = false
                        playOn(auto: false)
                    }
                )
                .focused($focus, equals: .keepWatching)
                PlayerCapsuleButton(label: L("Stop"), action: { close() })
                    .focused($focus, equals: .stop)
            }
        }
        .padding(EnglobedTheme.Design.space40)
        .background(EnglobedTheme.Design.opaqueSurface, in: .rect(cornerRadius: EnglobedTheme.Design.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
        .transition(.opacity)
    }
}
