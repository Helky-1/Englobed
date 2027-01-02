import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class YouTubeLocalDataCenter {
    static let shared = YouTubeLocalDataCenter()
    static let didChange = Notification.Name("englobed.youtube-local-data.didChange")

    private let repository: YouTubeLocalDataRepository
    private var operationTail: Task<Void, Never>?

    private(set) var settings = YouTubeLocalSettings()
    private(set) var recents: [YouTubeVideoID] = []
    private(set) var progress: [String: YouTubeProgress] = [:]
    private(set) var favorites = MusicFavorites()
    private(set) var musicQueue = YouTubeMusicQueueSnapshot.empty
    private(set) var musicQueueRevision = YouTubeMusicQueueRevision()
    private var pendingSnapshotWriteCount = 0
    @ObservationIgnored private(set) var snapshotWriteGeneration: UInt64 = 0
    private(set) var musicPlaylists: [YouTubeMusicPlaylist] = []
    private(set) var savedCollections: [YouTubeMusicSavedCollection] = []
    private(set) var subscriptions: [YouTubeLocalSubscription] = []
    private(set) var history: [YouTubeLocalHistoryEntry] = []
    private(set) var watchLater: [YouTubeLocalWatchLaterEntry] = []
    private(set) var searchHistory: [String] = []
    private(set) var playbackPreferences = YouTubeLocalPlaybackPreferences()
    private(set) var contentFilters = YouTubeLocalContentFilters.empty
    /// Vidéos YouTube reprenables de la rangée « Reprendre » de l'accueil,
    /// recalculées dans `apply()` quand l'historique, la progression ou les
    /// filtres changent (limite 10, filtres de contenu, barre de progression).
    private(set) var resumeItems: [Item] = []
    private(set) var isLoaded = false
    private(set) var loadFailed = false
    private(set) var lastOperationFailed = false
    private(set) var schemaVersion: Int?
    private(set) var lastLoadError: String?

    init(
        repository: YouTubeLocalDataRepository = YouTubeLocalDataRepository(
            storage: YouTubeLocalDataLiveStorage()
        )
    ) {
        self.repository = repository
    }

    var musicQueueState: YouTubeMusicQueueState {
        YouTubeMusicQueueState(
            snapshot: musicQueue,
            revision: musicQueueRevision,
            pendingWriteCount: pendingSnapshotWriteCount
        )
    }

    func load() async {
        _ = await loadState()
    }

    func loadState() async -> YouTubeMusicQueueState? {
        let previous = operationTail
        let task = Task { @MainActor () -> YouTubeMusicQueueState? in
            await previous?.value
            if !self.isLoaded {
                await self.refresh()
            }
            guard self.isLoaded else { return nil }
            return self.musicQueueState
        }
        operationTail = Task { @MainActor in
            _ = await task.value
        }
        return await task.value
    }

    @discardableResult
    func update(
        _ transform: @escaping @Sendable (inout YouTubeLocalSnapshot) -> Void
    ) -> Task<Void, Never> {
        pendingSnapshotWriteCount += 1
        snapshotWriteGeneration &+= 1
        let previous = operationTail
        let task = Task { @MainActor in
            defer { self.pendingSnapshotWriteCount -= 1 }
            await previous?.value
            await self.refreshIfNeeded()
            guard self.isLoaded else { return }
            do {
                let updated = try await self.repository.update(transform)
                self.apply(updated)
                self.lastOperationFailed = false
                NotificationCenter.default.post(name: Self.didChange, object: nil)
            } catch {
                self.lastOperationFailed = true
                AppLog.warn("youtube-data", "local data write failed")
            }
        }
        operationTail = task
        return task
    }

    @discardableResult
    func updateProgress(_ entries: [String: YouTubeProgress]) -> Task<Void, Never> {
        pendingSnapshotWriteCount += 1
        snapshotWriteGeneration &+= 1
        let previous = operationTail
        let task = Task { @MainActor in
            defer { self.pendingSnapshotWriteCount -= 1 }
            await previous?.value
            await self.refreshIfNeeded()
            guard self.isLoaded else { return }
            do {
                let updated = try await self.repository.updateProgressCheckpoint(entries)
                self.apply(updated)
                self.lastOperationFailed = false
                NotificationCenter.default.post(name: Self.didChange, object: nil)
            } catch {
                self.lastOperationFailed = true
                AppLog.warn("youtube-data", "progress checkpoint write failed")
            }
        }
        operationTail = task
        return task
    }

    @discardableResult
    func updateSettings(
        _ transform: @escaping @Sendable (inout YouTubeLocalSettings) -> Void
    ) -> Task<Void, Never> {
        update { snapshot in
            var settings = snapshot.settings
            transform(&settings)
            snapshot.apply(settings: settings)
        }
    }

    @discardableResult
    func updatePlaybackPreferences(
        _ transform: @escaping @Sendable (inout YouTubeLocalPlaybackPreferences) -> Void
    ) -> Task<Void, Never> {
        update { snapshot in
            var preferences = snapshot.playbackPreferences
            transform(&preferences)
            snapshot.playbackPreferences = preferences
        }
    }

    @discardableResult
    func save(musicQueue queue: YouTubeMusicQueueSnapshot) -> Task<Void, Never> {
        update { snapshot in
            snapshot.save(musicQueue: queue)
        }
    }

    @discardableResult
    func commitStartup(
        _ intention: YouTubeMusicQueueStartupIntention,
        isCurrent: @escaping @MainActor () -> Bool,
        publish: @escaping YouTubeMusicQueueStartupPublish
    ) -> Task<YouTubeMusicQueueStartupSaveResult, Never> {
        pendingSnapshotWriteCount += 1
        snapshotWriteGeneration &+= 1
        let previous = operationTail
        let task = Task { @MainActor () -> YouTubeMusicQueueStartupSaveResult in
            defer { self.pendingSnapshotWriteCount -= 1 }
            await previous?.value
            guard isCurrent() else { return .cancelled }
            await self.refreshIfNeeded()
            guard isCurrent() else { return .cancelled }
            guard self.isLoaded else { return .loadFailed }
            do {
                let result = try await self.repository.updateMusicQueueForStartup(
                    initial: intention.initial,
                    initialRevision: intention.initialRevision,
                    requested: intention.requested,
                    latestRevision: self.musicQueueRevision,
                    historyLimit: intention.historyLimit
                )
                switch result {
                case let .rejected(reason):
                    return isCurrent() ? .rejected(reason) : .cancelled
                case let .saved(updated):
                    self.apply(updated)
                    self.lastOperationFailed = false
                    NotificationCenter.default.post(name: Self.didChange, object: nil)
                    let publication = YouTubeMusicQueueStartupPublication(
                        queue: updated.musicQueue,
                        revision: self.musicQueueRevision
                    )
                    guard isCurrent() else { return .cancelled }
                    guard publish(publication) else {
                        return isCurrent() ? .publicationFailed : .cancelled
                    }
                    return .published(publication)
                }
            } catch {
                self.lastOperationFailed = true
                AppLog.warn("youtube-data", "music queue startup write failed")
                return isCurrent() ? .persistenceFailed : .cancelled
            }
        }
        operationTail = Task { @MainActor in
            _ = await task.value
        }
        return task
    }

    @discardableResult
    func recordPlayback(
        metadata: YouTubeLocalVideoMetadata,
        at date: Date = .now,
        rememberRecent: Bool,
        recordHistory: Bool
    ) -> Task<Void, Never>? {
        guard rememberRecent || recordHistory else { return nil }
        let timestamp = date.timeIntervalSince1970
        return update { snapshot in
            if recordHistory {
                snapshot.recordPlayback(metadata: metadata, at: timestamp)
            }
            if rememberRecent {
                snapshot.remember(recent: metadata.videoID)
            }
        }
    }

    @discardableResult
    func toggle(subscription: YouTubeLocalSubscription) -> Task<Void, Never> {
        update { snapshot in
            snapshot.toggle(subscription: subscription)
        }
    }

    @discardableResult
    func toggleWatchLater(
        metadata: YouTubeLocalVideoMetadata,
        at date: Date = .now
    ) -> Task<Void, Never> {
        let timestamp = date.timeIntervalSince1970
        return update { snapshot in
            snapshot.toggleWatchLater(metadata: metadata, at: timestamp)
        }
    }

    @discardableResult
    func removeWatchLater(_ videoID: YouTubeVideoID) -> Task<Void, Never> {
        update { snapshot in
            snapshot.removeWatchLater(videoID)
        }
    }

    @discardableResult
    func hideVideo(
        metadata: YouTubeLocalVideoMetadata,
        at date: Date = .now
    ) -> Task<Void, Never> {
        let timestamp = date.timeIntervalSince1970
        return updateContentFilters { filters in
            filters = YouTubeLocalContentFilterPolicy.hiding(
                video: metadata,
                at: timestamp,
                in: filters
            ).filters
        }
    }

    @discardableResult
    func hideChannel(_ channel: YouTubeLocalSubscription) -> Task<Void, Never> {
        updateContentFilters { filters in
            filters = YouTubeLocalContentFilterPolicy.hiding(channel: channel, in: filters).filters
        }
    }

    @discardableResult
    func unhideVideo(_ videoID: YouTubeVideoID) -> Task<Void, Never> {
        updateContentFilters { filters in
            filters = YouTubeLocalContentFilterPolicy.removing(video: videoID, from: filters)
        }
    }

    @discardableResult
    func unhideChannel(_ channelID: YouTubeChannelID) -> Task<Void, Never> {
        updateContentFilters { filters in
            filters = YouTubeLocalContentFilterPolicy.removing(channel: channelID, from: filters)
        }
    }

    @discardableResult
    func setHidesShorts(_ value: Bool) -> Task<Void, Never> {
        updateContentFilters { $0.hidesShorts = value }
    }

    @discardableResult
    func remember(search query: String) -> Task<Void, Never> {
        update { snapshot in
            snapshot.remember(search: query)
        }
    }

    @discardableResult
    func clearSearchHistory() -> Task<Void, Never> {
        update { snapshot in
            snapshot.searchHistory = []
        }
    }

    @discardableResult
    func clearMusicStatisticsSources() -> Task<Void, Never> {
        update { snapshot in
            snapshot.clearMusicStatisticsSources()
        }
    }

    func snapshotForTransfer() async -> YouTubeLocalSnapshot? {
        let previous = operationTail
        let task = Task { @MainActor () -> YouTubeLocalSnapshot? in
            await previous?.value
            await self.refreshIfNeeded()
            guard self.isLoaded else { return nil }
            return try? await self.repository.snapshot()
        }
        operationTail = Task { @MainActor in
            _ = await task.value
        }
        return await task.value
    }

    func replaceForTransfer(with snapshot: YouTubeLocalSnapshot) async -> Bool {
        pendingSnapshotWriteCount += 1
        snapshotWriteGeneration &+= 1
        let previous = operationTail
        let task = Task { @MainActor () -> Bool in
            defer { self.pendingSnapshotWriteCount -= 1 }
            await previous?.value
            await self.refreshIfNeeded()
            guard self.isLoaded else { return false }
            do {
                let written = try await self.repository.replace(with: snapshot)
                self.apply(written)
                self.lastOperationFailed = false
                YouTubeFocusCache.removeAll()
                NotificationCenter.default.post(name: Self.didChange, object: nil)
                return true
            } catch {
                self.lastOperationFailed = true
                AppLog.warn("youtube-data", "local data import failed")
                return false
            }
        }
        operationTail = Task { @MainActor in
            _ = await task.value
        }
        return await task.value
    }

    private func updateContentFilters(
        _ transform: @escaping @Sendable (inout YouTubeLocalContentFilters) -> Void
    ) -> Task<Void, Never> {
        let write = update { snapshot in
            var filters = snapshot.contentFilters
            transform(&filters)
            snapshot.contentFilters = filters
        }
        let task = Task { @MainActor in
            await write.value
            if !self.lastOperationFailed {
                YouTubeFocusCache.removeAll()
            }
        }
        operationTail = task
        return task
    }

    private func apply(_ snapshot: YouTubeLocalSnapshot) {
        let resumeDataChanged = snapshot.history != history
            || snapshot.progress != progress
            || snapshot.contentFilters != contentFilters
        settings = snapshot.settings
        recents = snapshot.recents
        progress = snapshot.progress
        favorites = snapshot.favorites
        let queueRevisionUpdated = musicQueueRevision.applyQueueChange(
            from: musicQueue,
            to: snapshot.musicQueue
        )
        precondition(queueRevisionUpdated, "Music queue revision overflow")
        musicQueue = snapshot.musicQueue
        musicPlaylists = snapshot.musicPlaylists
        savedCollections = snapshot.savedCollections
        subscriptions = snapshot.subscriptions
        history = snapshot.history
        watchLater = snapshot.watchLater
        searchHistory = snapshot.searchHistory
        playbackPreferences = snapshot.playbackPreferences
        contentFilters = snapshot.contentFilters
        if resumeDataChanged {
            // Après l'affectation de history, progress et contentFilters.
            resumeItems = YouTubeResumeItems.items(from: history, filters: contentFilters)
        }
        schemaVersion = snapshot.schemaVersion
        lastLoadError = nil
        isLoaded = true
        loadFailed = false
    }

    private func refreshIfNeeded() async {
        guard !isLoaded else { return }
        await refresh()
    }

    private func refresh() async {
        let startedAt = Date()
        loadFailed = false
        lastLoadError = nil
        schemaVersion = nil
        do {
            let snapshot = try await repository.snapshot()
            apply(snapshot)
            lastOperationFailed = false
            YouTubeDiagnosticsStore.shared.record(
                stage: "localData.success",
                duration: Date().timeIntervalSince(startedAt),
                message: "schema=\(snapshot.schemaVersion)"
            )
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        } catch {
            if let dataError = error as? YouTubeLocalDataError,
               case .unsupportedSchemaVersion(let version) = dataError {
                schemaVersion = version
            }
            let description = YouTubeDiagnosticsStore.redacted(String(describing: error))
            lastLoadError = description
            isLoaded = false
            loadFailed = true
            lastOperationFailed = true
            YouTubeDiagnosticsStore.shared.record(
                stage: "localData.failure",
                duration: Date().timeIntervalSince(startedAt),
                message: "schema=\(schemaVersion.map(String.init) ?? "unknown") targetSchema=\(YouTubeLocalSnapshot.currentSchemaVersion) error=\(description)"
            )
            AppLog.warn("youtube-data", "local data load or migration failed: \(description)")
        }
    }
}
