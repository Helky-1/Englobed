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
    private var writeTail: Task<Void, Never>?

    private(set) var settings = YouTubeLocalSettings()
    private(set) var recents: [YouTubeVideoID] = []
    private(set) var progress: [String: YouTubeProgress] = [:]
    private(set) var favorites = MusicFavorites()
    private(set) var musicQueue = YouTubeMusicQueueSnapshot.empty
    private(set) var isLoaded = false
    private(set) var lastOperationFailed = false

    init(
        repository: YouTubeLocalDataRepository = YouTubeLocalDataRepository(
            storage: YouTubeLocalDataLiveStorage()
        )
    ) {
        self.repository = repository
    }

    func load() async {
        if let writeTail { await writeTail.value }
        guard !isLoaded else { return }
        await refresh()
    }

    @discardableResult
    func update(
        _ transform: @escaping @Sendable (inout YouTubeLocalSnapshot) -> Void
    ) -> Task<Void, Never> {
        let previous = writeTail
        let task = Task { @MainActor in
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
        writeTail = task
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
    func save(musicQueue queue: YouTubeMusicQueueSnapshot) -> Task<Void, Never> {
        update { snapshot in
            snapshot.save(musicQueue: queue)
        }
    }

    private func apply(_ snapshot: YouTubeLocalSnapshot) {
        settings = snapshot.settings
        recents = snapshot.recents
        progress = snapshot.progress
        favorites = snapshot.favorites
        musicQueue = snapshot.musicQueue
        isLoaded = true
    }

    private func refreshIfNeeded() async {
        guard !isLoaded else { return }
        await refresh()
    }

    private func refresh() async {
        do {
            apply(try await repository.snapshot())
            lastOperationFailed = false
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        } catch {
            isLoaded = false
            lastOperationFailed = true
            AppLog.warn("youtube-data", "local data load or migration failed")
        }
    }
}
