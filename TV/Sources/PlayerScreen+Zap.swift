import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit
import YouTubeMusicKit
// MARK: - Zap / channel change

extension PlayerScreen {
    /// Suivant / précédent sur la liste de travail bornée (catégorie / récents / fenêtre).
    /// Debounce 400 ms : seules les presses pendant l’attente mettent à jour la cible ;
    /// le flux courant n’est fermé qu’au commit (puis ouverture du suivant).
    func changeChannel(_ step: Int) async {
        // Recherche d’épisode : ne pas zap. Un commit chaîne en cours, lui, est remplaçable.
        if let finding, pendingZapItem == nil, !finding.isChannel { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        guard let fromId else { return }
        if pendingZapItem == nil, let model, !model.request.item.isChannel { return }
        guard let next = IPTVStore.shared.zap(from: fromId, step: step) else { return }
        ZapHistory.note(fromId)
        queueChannelChange(to: next)
    }

    /// Dernière chaîne de `ZapHistory`, même debounce 400 ms que Haut/Bas (un seul créneau).
    func zapPreviousChannel() {
        if let finding, pendingZapItem == nil, !finding.isChannel { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        guard let fromId else { return }
        if pendingZapItem == nil, let model, !model.request.item.isChannel { return }
        guard let previousId = ZapHistory.previousId(excluding: fromId),
              let channel = IPTVStore.shared.channel(id: previousId) else { return }
        let next = channel.asItem(now: IPTVStore.shared.nowAndNext(for: previousId).now)
        ZapHistory.note(fromId)
        queueChannelChange(to: next)
    }

    /// Sélection explicite depuis le browser in-player (le browser se ferme côté chrome).
    func selectChannel(_ id: String, categoryId: String) async {
        Preferences.set(categoryId, for: .liveGroup)
        IPTVStore.shared.invalidateZapWorkspace()
        if let finding, pendingZapItem == nil, !finding.isChannel { return }
        let fromId = pendingZapItem?.id ?? model?.request.item.id ?? zapAnchorId
        if fromId == id { return }
        guard let channel = IPTVStore.shared.channel(id: id) else { return }
        let pair = IPTVStore.shared.nowAndNext(for: id)
        let next = channel.asItem(now: pair.now)
        if let fromId { ZapHistory.note(fromId) }
        queueChannelChange(to: next)
    }

    func queueChannelChange(to next: Item) {
        pendingZapItem = next
        pendingZapRequest = nil
        zapAnchorId = next.id
        finding = next
        startupFailure = nil
        presentZapBanner(for: next)
        IPTVStore.shared.markZapStart()
        IPTVStore.shared.logZap("press")
        let pressed = zapTurn.press()
        if pressed.endPlayback {
            // Commit précédent avait déjà pris le créneau : le libérer avant le suivant.
            IPTVStore.shared.endPlayback(owner: zapSlotOwner)
        }
        zapSlotOwner = nil
        zapTurn = pressed.next
        let token = zapTurn.token
        cancelZapWork()
        // Prefetch URL sans créneau pendant le debounce (barrière intacte sur le flux courant).
        zapPrefetchTask = Task {
            let resolved = await IPTVStore.shared.resolvePlayRequest(for: next)
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            if let resolved, resolved.item.id == next.id {
                pendingZapRequest = resolved
            }
        }
        zapDebounceTask = Task {
            let delayMs = UInt64(IPTVZapDebounce.delay * 1000)
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            // Laisse une chance au prefetch encore en cours (souvent déjà fini).
            if pendingZapRequest == nil, let prefetch = zapPrefetchTask {
                await prefetch.value
            }
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            let target = pendingZapItem
            let prefetched = pendingZapRequest
            pendingZapItem = nil
            pendingZapRequest = nil
            await commitChannelChange(to: target, prefetched: prefetched, token: token)
        }
    }

    func cancelZapWork() {
        IPTVStore.shared.invalidatePlayRequestPrefetch()
        zapDebounceTask?.cancel()
        zapDebounceTask = nil
        zapPrefetchTask?.cancel()
        zapPrefetchTask = nil
        zapEPGTask?.cancel()
        zapEPGTask = nil
    }

    /// Ferme le flux courant **avant** d’ouvrir le suivant (grâce barrière + un seul flux).
    func commitChannelChange(to next: Item?, prefetched: PlayRequest? = nil, token: UInt64) async {
        guard zapTurn.isCurrent(token) else { return }
        guard let next else {
            finding = nil
            dismissZapBanner(animated: false)
            return
        }
        finding = next
        defer {
            if zapTurn.isCurrent(token) { finding = nil }
        }
        startupFailure = nil
        // EPG ponctuel pour l’overlay (now/next) — sous-ensemble voisin, pas le guide mondial.
        zapEPGTask?.cancel()
        zapEPGTask = Task {
            await IPTVStore.shared.prefetchEPG(for: [next.id], limit: 2)
        }
        let reuse = prefetched?.item.id == next.id ? prefetched : nil
        // Zap doux : même PlayerModel / VideoSurface / bag ; HDMI non remis à nil.
        if let live = model, live.canSwitchLiveChannel {
            // Masque la surface noire pendant le trou stop → 1ʳᵉ frame.
            await live.captureZapFreezeFrame(generation: live.loadGeneration)
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            live.prepareLiveChannelSwitch()
            guard !Task.isCancelled, zapTurn.isCurrent(token) else { return }
            guard let request = await IPTVStore.shared.makePlayRequest(for: next, prefetched: reuse) else {
                dismissZapBanner(animated: false)
                if zapTurn.isCurrent(token) {
                    live.markChannelSwitchFailed(
                        IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
                    )
                }
                return
            }
            guard noteZapSlot(token, owner: request.iptvPlaybackOwner) else { return }
            guard live.switchLiveChannel(to: request) else {
                IPTVStore.shared.endPlayback(owner: request.iptvPlaybackOwner)
                finishZapCommit(token)
                return
            }
            finishZapCommit(token)
            return
        }
        // Repli : première lecture / modèle hors service → stop + nouveau modèle.
        model?.stop()
        model = nil
        guard zapTurn.isCurrent(token) else { return }
        guard let request = await IPTVStore.shared.makePlayRequest(for: next, prefetched: reuse) else {
            dismissZapBanner(animated: false)
            if zapTurn.isCurrent(token) {
                startupFailure = IPTVStore.shared.lastPlayError ?? L("This channel didn't play.")
            }
            return
        }
        guard noteZapSlot(token, owner: request.iptvPlaybackOwner) else { return }
        await start(request)
        guard zapTurn.isCurrent(token), !Task.isCancelled,
              IPTVStore.shared.isCurrentOwner(request.iptvPlaybackOwner) else {
            if model?.request.id == request.id { model?.stop() }
            IPTVStore.shared.endPlayback(owner: request.iptvPlaybackOwner)
            return
        }
        finishZapCommit(token)
    }

    /// `beginPlayback` a réussi : une pression plus récente doit libérer ce créneau.
    func noteZapSlot(_ token: UInt64, owner: IPTVPlaybackLease.Owner?) -> Bool {
        guard let owner, zapTurn.isCurrent(token), !Task.isCancelled,
              IPTVStore.shared.isCurrentOwner(owner) else {
            IPTVStore.shared.endPlayback(owner: owner)
            return false
        }
        if let marked = zapTurn.markSlotOpened(token: token) {
            zapTurn = marked
        }
        guard zapTurn.isCurrent(token), IPTVStore.shared.isCurrentOwner(owner) else {
            IPTVStore.shared.endPlayback(owner: owner)
            return false
        }
        zapSlotOwner = owner
        iptvPlaybackOwner = owner
        return true
    }

    func finishZapCommit(_ token: UInt64) {
        guard let steady = zapTurn.finishCommit(token: token) else { return }
        zapTurn = steady
        zapSlotOwner = nil
    }

    /// Visible tout de suite (pas d’animation d’entrée) : le contenu est là avant 100 ms.
    func presentZapBanner(for item: Item) {
        guard item.isChannel else { return }
        zapBannerPress &+= 1
        zapBannerChannelId = item.id
        zapBannerItemNumber = item.channelNumber
        ZapPhaseModel.shared.set(.idle)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            zapBannerShown = true
        }
    }

    func dismissZapBanner(animated: Bool) {
        guard zapBannerShown else { return }
        if animated {
            withAnimation(Motion.ease(Motion.base)) {
                zapBannerShown = false
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                zapBannerShown = false
            }
        }
    }
}
