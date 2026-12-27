import Foundation
import YouTubeKit
import YouTubeMusicKit

extension MusicPlaybackSession {
    func cancelRadioReload() {
        radioGeneration &+= 1
        radioTask?.cancel()
        radioTask = nil
        radioFailedToken = nil
    }

    func reloadRadioIfNeeded(
        after player: PlayerModel,
        session: Session,
        prefs: Preferences,
        allowsEnded: Bool = false
    ) {
        guard model === player,
              phase == .loaded || (allowsEnded && phase == .ended),
              radioTask == nil,
              let radio = player.request.radio,
              radioFailedToken != radio.continuation,
              YouTubeMusicRadioPolicy.shouldReload(
                  queueCount: player.request.queue.count,
                  continuation: radio.continuation,
                  isLoading: false
              ),
              let token = radio.continuation else { return }

        radioGeneration &+= 1
        let generation = radioGeneration
        let seedVideoID = radio.seedVideoID
        radioTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performRadioReload(
                seedVideoID: seedVideoID,
                token: token,
                generation: generation,
                session: session,
                prefs: prefs
            )
        }
    }

    func advanceFinishedRadio(
        player: PlayerModel,
        session: Session,
        prefs: Preferences
    ) async {
        guard model === player, phase == .ended else { return }
        if let next = nextItem {
            play(next, expecting: player.request.id, session: session, prefs: prefs)
            return
        }
        guard let radio = player.request.radio, let token = radio.continuation else {
            if failureKind != .radio { finishPlayback() }
            return
        }
        guard radioFailedToken != token else { return }

        reloadRadioIfNeeded(
            after: player,
            session: session,
            prefs: prefs,
            allowsEnded: true
        )
        if let task = radioTask {
            await task.value
        }
        guard model === player, phase == .ended else { return }
        if let next = nextItem {
            play(next, expecting: player.request.id, session: session, prefs: prefs)
        } else if player.request.radio?.continuation == nil, failureKind != .radio {
            finishPlayback()
        }
    }

    private func performRadioReload(
        seedVideoID: YouTubeVideoID,
        token: String,
        generation: UInt64,
        session: Session,
        prefs: Preferences
    ) async {
        defer {
            if radioGeneration == generation {
                radioTask = nil
            }
        }
        do {
            let page = try await radioClient.watchQueuePage(continuation: token)
            guard YouTubeMusicRadioPolicy.acceptsReload(
                currentSeedVideoID: model?.request.radio?.seedVideoID,
                expectedSeedVideoID: seedVideoID,
                currentContinuation: model?.request.radio?.continuation,
                expectedContinuation: token,
                currentGeneration: radioGeneration,
                expectedGeneration: generation,
                isCancelled: Task.isCancelled
            ), let player = model, let radio = player.request.radio else { return }
            let songs = player.request.queue.compactMap(\.musicSong)
            guard songs.count == player.request.queue.count else { return }

            let merged = YouTubeMusicRadioPolicy.appending(
                page,
                to: radio,
                queue: songs
            )
            player.request.radio = merged.state
            player.request.queue = MusicItemBridge.items(for: merged.queue)
            player.nextEpisode = nextItem
            lastRequest = player.request
            radioFailedToken = nil
            if failureKind == .radio {
                failureMessage = nil
                failureKind = nil
            }
            MusicNowPlaying.updateCommands(engine: player.engine, request: player.request)
            if let queue = MusicItemBridge.queueSnapshot(
                current: player.request.item,
                upNext: player.request.queue,
                history: player.request.youTubeQueueHistory,
                originalQueueIDs: player.request.musicOriginalQueueIDs
            ) {
                let reconciled = YouTubeMusicQueuePolicy.reconcilingOriginalOrder(queue)
                player.request.musicOriginalQueueIDs = reconciled.originalQueueIDs
                lastRequest = player.request
                let write = center.save(musicQueue: reconciled)
                await write.value
            }
            prefetchNext(after: player.request)
            if phase == .ended, let next = nextItem {
                play(next, expecting: player.request.id, session: session, prefs: prefs)
            }
        } catch {
            guard YouTubeMusicRadioPolicy.acceptsReload(
                currentSeedVideoID: model?.request.radio?.seedVideoID,
                expectedSeedVideoID: seedVideoID,
                currentContinuation: model?.request.radio?.continuation,
                expectedContinuation: token,
                currentGeneration: radioGeneration,
                expectedGeneration: generation,
                isCancelled: Task.isCancelled
            ), model != nil else { return }
            radioFailedToken = token
            failureMessage = L("Radio update failed. Try again.")
            failureKind = .radio
        }
    }
}
