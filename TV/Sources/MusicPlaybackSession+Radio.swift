import Foundation
import YouTubeKit
import YouTubeMusicKit

@MainActor
private final class PendingMusicRadioWrite {
    var task: Task<Void, Never>?
}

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
        let initial = center.musicQueueState
        let sourceQueueEntryID = MusicItemBridge.queueIdentity(for: player.request.item)
        let radioState = radio
        radioTask = Task { @MainActor [weak self, weak player] in
            guard let self, let player else { return }
            await self.performRadioReload(
                player: player,
                initial: initial,
                sourceQueueEntryID: sourceQueueEntryID,
                radioState: radioState,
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

    private func acceptsRadioReload(
        player: PlayerModel,
        seedVideoID: YouTubeVideoID,
        token: String,
        generation: UInt64
    ) -> Bool {
        guard model === player else { return false }
        return YouTubeMusicRadioPolicy.acceptsReload(
            currentSeedVideoID: player.request.radio?.seedVideoID,
            expectedSeedVideoID: seedVideoID,
            currentContinuation: player.request.radio?.continuation,
            expectedContinuation: token,
            currentGeneration: radioGeneration,
            expectedGeneration: generation,
            isCancelled: Task.isCancelled
        )
    }

    private func performRadioReload(
        player: PlayerModel,
        initial: YouTubeMusicQueueState,
        sourceQueueEntryID: String,
        radioState: YouTubeMusicRadioState,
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

        func isCurrentReload() -> Bool {
            acceptsRadioReload(
                player: player,
                seedVideoID: seedVideoID,
                token: token,
                generation: generation
            )
        }

        func loadLatest() async -> YouTubeMusicQueueState? {
            await center.load()
            return center.musicQueueState
        }

        let write = PendingMusicRadioWrite()
        let client = radioClient

        func commitReload(_ value: YouTubeMusicRadioReloadCommit) -> Bool {
            guard isCurrentReload(),
                  center.isLoaded,
                  center.musicQueueState == value.latest,
                  let currentSong = value.queue.current,
                  player.request.item.musicSong == currentSong else {
                return false
            }
            player.request.radio = value.radioState
            player.request.queue = MusicItemBridge.items(for: value.queue.upNext)
            player.request.youTubeQueueHistory = MusicItemBridge.items(for: value.queue.history)
            player.request.musicOriginalQueueIDs = value.queue.originalQueueIDs
            player.nextEpisode = nextItem
            lastRequest = player.request
            radioFailedToken = nil
            if failureKind == .radio {
                failureMessage = nil
                failureKind = nil
            }
            MusicNowPlaying.updateCommands(engine: player.engine, request: player.request)
            write.task = center.save(musicQueue: value.queue)
            return true
        }

        let outcome: YouTubeMusicRadioReloadOutcome
        do {
            outcome = try await queueTransitionCoordinator.performRadioReload(
                initial: initial,
                intention: YouTubeMusicRadioReloadIntention(
                    sourceQueueEntryID: sourceQueueEntryID,
                    state: radioState
                ),
                resolve: {
                    try await client.watchQueuePage(continuation: token)
                },
                isCurrent: isCurrentReload,
                loadLatest: loadLatest,
                commit: commitReload
            )
        } catch {
            guard isCurrentReload() else { return }
            radioFailedToken = token
            failureMessage = L("Radio update failed. Try again.")
            failureKind = .radio
            return
        }

        guard outcome == .committed, let writeTask = write.task else { return }
        await writeTask.value
        guard model === player, radioGeneration == generation, !Task.isCancelled else { return }
        prefetchNext(after: player.request)
        if phase == .ended, let next = nextItem {
            play(next, expecting: player.request.id, session: session, prefs: prefs)
        }
    }
}
