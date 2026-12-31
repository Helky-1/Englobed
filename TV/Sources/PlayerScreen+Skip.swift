import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import Observation
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
// MARK: - Skip / up next

extension PlayerChrome {
    // MARK: Skipping and the next episode

    /// Someone's there: the run of episodes played on by themselves starts over.
    func input() {
        guard isChromeActive else { return }
        UnattendedPlays.count = 0
    }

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

    func offerKey(_ segment: MediaSegment) -> String {
        "\(model.request.id):\(model.loadGeneration):\(introID(segment))"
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

    var countdownTaskID: String? {
        guard counting, let activation = chromeActivation else { return nil }
        return String(activation)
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
        guard model.introDBOfferLifecycle.dismissedOfferKey != offerKey(offer) else { return false }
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
        guard isChromeActive else { return }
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
        guard isChromeActive else { return }
        let transitionKey = "\(model.request.id):\(model.loadGeneration):\(segment.map(introID) ?? "nil")"
        guard reconciliation.introKey != transitionKey else { return }
        reconciliation.introKey = transitionKey
        if model.introDBOfferLifecycle.offerKey != transitionKey {
            model.introDBOfferLifecycle = IntroDBOfferLifecycle()
        }
        freshTask?.cancel()
        freshTask = nil
        offerFresh = false
        // Segment quitté sans skip → consommé (ne réapparaît pas en avançant).
        if let previous = offer, segment.map(introID) != introID(previous) {
            model.consumeSkipSegment(introID(previous))
        }
        offer = nil
        guard skipAllowed, let segment else {
            model.introDBOfferLifecycle = IntroDBOfferLifecycle()
            return
        }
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
                model.introDBOfferLifecycle = IntroDBOfferLifecycle()
                model.consumeSkipSegment(sid)
                return
            }
            model.introDBOfferLifecycle = IntroDBOfferLifecycle()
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
            model.introDBOfferLifecycle = IntroDBOfferLifecycle()
            model.consumeSkipSegment(sid)
        }
    }

    func presentOffer(_ segment: MediaSegment) {
        guard isChromeActive else { return }
        let key = offerKey(segment)
        if model.introDBOfferLifecycle.offerKey != key {
            model.introDBOfferLifecycle.offerKey = key
            model.introDBOfferLifecycle.deadline = Date().addingTimeInterval(IntroDBSkipLogic.offerTimeoutSeconds)
            model.introDBOfferLifecycle.dismissedOfferKey = nil
        }
        guard let deadline = model.introDBOfferLifecycle.deadline else { return }
        offer = segment
        armOfferFreshness(
            for: introID(segment), requestID: model.request.id,
            generation: model.loadGeneration, deadline: deadline,
            visible: model.introDBOfferLifecycle.dismissedOfferKey != key
        )
    }

    func restoreOfferFreshness() {
        freshTask?.cancel()
        freshTask = nil
        offerFresh = false
        guard let current = offer, let deadline = model.introDBOfferLifecycle.deadline else { return }
        guard skipAllowed, model.activeSkipSegment?.id == current.id else {
            offer = nil
            model.introDBOfferLifecycle = IntroDBOfferLifecycle()
            return
        }
        let key = offerKey(current)
        armOfferFreshness(
            for: introID(current), requestID: model.request.id,
            generation: model.loadGeneration, deadline: deadline,
            visible: model.introDBOfferLifecycle.dismissedOfferKey != key
        )
    }

    func armOfferFreshness(
        for sid: String, requestID: UUID, generation: UInt64, deadline: Date, visible: Bool = true
    ) {
        freshTask?.cancel()
        freshTask = nil
        let key = "\(requestID):\(generation):\(sid)"
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else {
            offerFresh = false
            if model.introDBOfferLifecycle.offerKey == key {
                model.introDBOfferLifecycle = IntroDBOfferLifecycle()
            }
            if offer.map(introID) == sid {
                model.consumeSkipSegment(sid)
                offer = nil
            }
            return
        }
        guard let activation = chromeActivation else {
            offerFresh = false
            return
        }
        offerFresh = visible
        freshTask = Task {
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled, activation == chromeActivation,
                  model.introDBOfferLifecycle.offerKey == key,
                  model.introDBOfferLifecycle.deadline == deadline,
                  model.request.id == requestID, model.loadGeneration == generation,
                  offer.map(introID) == sid else { return }
            offerFresh = false
            freshTask = nil
            // Timeout 10 s sans usage → consommé (ne réapparaît pas).
            model.consumeSkipSegment(sid)
            offer = nil
            model.introDBOfferLifecycle = IntroDBOfferLifecycle()
        }
    }

    func skip(_ segment: MediaSegment) {
        guard isChromeActive else { return }
        input()
        offer = nil
        model.introDBOfferLifecycle = IntroDBOfferLifecycle()
        offerFresh = false
        freshTask?.cancel()
        freshTask = nil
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
        guard let activation = chromeActivation else { return }
        let requestID = model.request.id
        let deadline = Date().addingTimeInterval(3)
        notice = text
        noticeDeadline = deadline
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, activation == chromeActivation, noticeDeadline == deadline,
                  model.request.id == requestID else { return }
            notice = nil
            noticeDeadline = nil
            noticeTask = nil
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
        _ = playOnOutcome(auto: auto, item: item)
    }

    @discardableResult
    private func playOnOutcome(auto: Bool, item: Item? = nil) -> PlayerPlaybackFinishOutcome {
        guard isChromeActive else { return .stay }
        guard !playingOn else { return .replacingMedia }
        guard let next = item ?? automaticNextItem else {
            returnToSeriesDetail()
            close()
            return .closed
        }
        if auto, !model.request.isYouTubePlayback {
            let limit = prefs.stillWatching
            if limit > 0 && UnattendedPlays.count + 1 >= limit {
                askingStill = true
                if !model.paused && !model.finished { model.togglePause() }
                return .stay
            }
            UnattendedPlays.count += 1
        } else {
            input()
        }
        playingOn = true
        playNext(next)
        return .replacingMedia
    }

    @discardableResult
    func handlePlaybackFinished(_ done: Bool) -> PlayerPlaybackFinishOutcome {
        guard isChromeActive, done else { return .stay }
        let finishedKey = "\(model.request.id):\(model.loadGeneration)"
        if reconciliation.finishedKey == finishedKey {
            return reconciliation.finishedOutcome ?? .stay
        }
        reconciliation.finishedKey = finishedKey
        reconciliation.finishedOutcome = nil
        let outcome: PlayerPlaybackFinishOutcome
        if model.usesYouTubeUpNext, !model.isLive, !model.request.isTrailer {
            switch YouTubePlaybackPolicy.finishAction(
                autoplayEnabled: autoplayNext,
                hasNext: hasAutomaticNextItem,
                countdownRunning: counting,
                cancelled: upNextDismissed
            ) {
            case .playNext:
                outcome = playOnOutcome(auto: true)
            case .waitForCountdown:
                outcome = .countdown
            case .stay:
                outcome = .stay
            case .close:
                returnToSeriesDetail()
                close()
                outcome = .closed
            }
        } else if autoplayNext, model.nextEpisode != nil {
            outcome = playOnOutcome(auto: true)
        } else {
            returnToSeriesDetail()
            close()
            outcome = .closed
        }
        reconciliation.finishedOutcome = outcome
        return outcome
    }

    func upNextCard(_ next: Item) -> some View {
        HStack(spacing: EnglobedDesign.space24) {
            if let url = ArtURL.still(next, height: 512) {
                RefonteArtworkView(
                    url: url,
                    systemImage: "play.rectangle",
                    targetSize: nil
                )
                .containerRelativeFrame(.horizontal, count: 5, spacing: EnglobedDesign.space24)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(.rect(cornerRadius: EnglobedDesign.thumbnailRadius))
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                Text(model.request.queue.isEmpty && !model.request.isYouTubePlayback ? L("Next episode") : L("Up next"))
                    .font(EnglobedDesign.font(.caption1, .medium))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                Text(next.displayTitle)
                    .font(EnglobedDesign.font(.headline, .bold))
                    .foregroundStyle(EnglobedDesign.primaryText)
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
        .padding(EnglobedDesign.space24)
        .frame(maxWidth: 760, alignment: .leading)
        .background(EnglobedDesign.opaqueSurface, in: .rect(cornerRadius: EnglobedDesign.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius)
                .stroke(EnglobedDesign.border, lineWidth: 1)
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
            legacyPlayer: false
        )
    }

    var isRoadmapYouTubeUpNextFocused: Bool {
        usesRoadmapYouTubeUpNext && isUpNextFocused
    }

    func cancelAutoplay() {
        guard isChromeActive else { return }
        upNextDismissed = true
        countdownLeft = prefs.nextCountdown
        if !hasOpenPanel && (isUpNextFocused || !shown) {
            focus = shown ? .play : .surface
        }
    }

    var youTubeUpNextCard: some View {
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

    func enqueueYouTubeItem(_ item: Item, insertion: YouTubeQueueInsertion) {
        guard isChromeActive else { return }
        input()
        guard model.enqueueYouTube(item, insertion: insertion) else { return }
        show(model.youTubeQueueNotice(for: insertion))
    }

    var stillWatchingCard: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            Text(L("Are you still watching?"))
                .font(EnglobedDesign.font(.headline, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
            HStack(spacing: EnglobedDesign.space16) {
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
        .padding(EnglobedDesign.space40)
        .background(EnglobedDesign.opaqueSurface, in: .rect(cornerRadius: EnglobedDesign.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius)
                .stroke(EnglobedDesign.border, lineWidth: 1)
        }
        .transition(.opacity)
    }
}

enum PlayerPlaybackFinishOutcome {
    case stay
    case countdown
    case closed
    case replacingMedia
}

@Observable
@MainActor
final class PlayerChromeReconciliation {
    var finishedKey: String?
    var finishedOutcome: PlayerPlaybackFinishOutcome?
    var introKey: String?
    var itemKey: String?
}
