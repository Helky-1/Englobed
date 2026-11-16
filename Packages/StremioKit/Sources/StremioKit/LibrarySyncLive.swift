import Foundation

/// Synchronisation `libraryItem` avec debounce, cache local, conflit par `_mtime` (annexe A.7).
public final class LiveLibrarySyncService: LibrarySyncService, @unchecked Sendable {
    private let client: StremioHTTPClient
    private let authKeyProvider: @Sendable () -> String?
    private let lock = NSLock()
    private var local: [String: LibraryItem] = [:]
    private var lastFullPull: Date?
    private var inFlightPull: Task<[LibraryItem], Error>?
    private var debounceTasks: [String: Task<Void, Never>] = [:]
    private let cacheURL: URL?
    private let minPullInterval: TimeInterval = 30
    private let debounceDelay: TimeInterval = 2

    public init(
        client: StremioHTTPClient = StremioHTTPClient(),
        authKeyProvider: @escaping @Sendable () -> String?,
        cacheDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        self.client = client
        self.authKeyProvider = authKeyProvider
        if let cacheDirectory {
            let dir = cacheDirectory.appendingPathComponent("EnglobeD/library", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            cacheURL = dir.appendingPathComponent("library.json")
            loadDisk()
        } else {
            cacheURL = nil
        }
    }

    public func continueWatching() -> [LibraryItem] {
        lock.lock()
        defer { lock.unlock() }
        return local.values
            .filter { !$0.removed && !$0.state.isWatched && $0.state.timeOffset > 0 }
            .sorted { ($0.state.lastWatched?.date ?? $0._mtime.date) > ($1.state.lastWatched?.date ?? $1._mtime.date) }
    }

    /// Entrées bibliothèque (cœur / favoris Stremio), hors lignes retirées.
    public func libraryBoard() -> [LibraryItem] {
        lock.lock()
        defer { lock.unlock() }
        return local.values
            .filter { !$0.removed }
            .sorted { ($0.state.lastWatched?.date ?? $0._mtime.date) > ($1.state.lastWatched?.date ?? $1._mtime.date) }
    }

    public func item(id: String) -> LibraryItem? {
        lock.lock()
        defer { lock.unlock() }
        return local[id]
    }

    public func pull(force: Bool) async throws -> [LibraryItem] {
        if !force, let last = lastFullPull, Date().timeIntervalSince(last) < minPullInterval {
            return continueWatching()
        }
        if let existing = inFlightPull {
            return try await existing.value
        }
        let task = Task { try await self.performPull() }
        inFlightPull = task
        defer { inFlightPull = nil }
        return try await task.value
    }

    public func push(_ changes: [LibraryItem]) async throws {
        guard let authKey = authKeyProvider(), !changes.isEmpty else { return }
        let encoded = try changes.map { try Self.encodeJSONObject($0) }
        let result: DatastorePutResult = try await client.postEnvelope(
            DatastorePutResult.self,
            path: "api/datastorePut",
            body: [
                "authKey": authKey,
                "collection": "libraryItem",
                "changes": encoded,
            ]
        )
        guard result.success else {
            throw StremioAPIError(message: "Échec de synchronisation de la bibliothèque")
        }
        lock.lock()
        for item in changes {
            local[item._id] = item
        }
        lock.unlock()
        saveDisk()
    }

    public func recordProgress(item: LibraryItem, debounce: Bool) async {
        upsertLocal(item)
        if debounce {
            schedulePush(id: item._id)
        } else {
            cancelDebounce(id: item._id)
            try? await push([item])
        }
    }

    public func markWatched(_ item: LibraryItem) async {
        var updated = item
        updated.removed = false
        updated._mtime = FlexibleDate(Date())
        updated.state.flaggedWatched = max(1, updated.state.flaggedWatched)
        updated.state.timeOffset = updated.state.duration > 0 ? updated.state.duration : updated.state.timeOffset
        updated.state.lastWatched = FlexibleDate(Date())
        if updated.state.timesWatched == 0 {
            updated.state.timesWatched = 1
        }
        await recordProgress(item: updated, debounce: false)
    }

    public func markUnwatched(_ item: LibraryItem) async {
        var updated = item
        updated.removed = false
        updated._mtime = FlexibleDate(Date())
        updated.state.flaggedWatched = 0
        updated.state.timeOffset = 0
        updated.state.timesWatched = 0
        await recordProgress(item: updated, debounce: false)
    }

    /// Cœur / bibliothèque Stremio : `included` remet `removed=false`, sinon retire la ligne.
    public func setInLibrary(_ item: LibraryItem, included: Bool) async {
        var updated = item
        updated.removed = !included
        updated._mtime = FlexibleDate(Date())
        if included {
            updated.state.lastWatched = updated.state.lastWatched ?? FlexibleDate(Date())
        }
        await recordProgress(item: updated, debounce: false)
    }

    public func removeFromContinueWatching(_ item: LibraryItem) async {
        var updated = item
        updated.removed = true
        updated._mtime = FlexibleDate(Date())
        await recordProgress(item: updated, debounce: false)
    }

    // MARK: - Private

    private func performPull() async throws -> [LibraryItem] {
        guard let authKey = authKeyProvider() else { return continueWatching() }
        let remote: [LibraryItem] = try await client.postEnvelope(
            [LibraryItem].self,
            path: "api/datastoreGet",
            body: [
                "authKey": authKey,
                "collection": "libraryItem",
                "ids": [String](),
                "all": true,
            ]
        )

        var toPush: [LibraryItem] = []
        lock.lock()
        for remoteItem in remote {
            switch LibraryMerge.resolve(local: local[remoteItem._id], remote: remoteItem) {
            case .takeRemote(let item):
                if item.removed {
                    local.removeValue(forKey: item._id)
                } else {
                    local[item._id] = item
                }
            case .pushLocal:
                if let localItem = local[remoteItem._id] { toPush.append(localItem) }
            case .keepLocal:
                break
            }
        }
        lastFullPull = Date()
        lock.unlock()
        saveDisk()
        if !toPush.isEmpty {
            try? await push(toPush)
        }
        return continueWatching()
    }

    private func upsertLocal(_ item: LibraryItem) {
        lock.lock()
        local[item._id] = item
        lock.unlock()
        saveDisk()
    }

    private func schedulePush(id: String) {
        cancelDebounce(id: id)
        debounceTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.debounceDelay ?? 2))
            guard !Task.isCancelled, let self else { return }
            self.lock.lock()
            let item = self.local[id]
            self.lock.unlock()
            guard let item else { return }
            try? await self.push([item])
        }
    }

    private func cancelDebounce(id: String) {
        debounceTasks[id]?.cancel()
        debounceTasks[id] = nil
    }

    private func loadDisk() {
        guard let cacheURL, let data = try? Data(contentsOf: cacheURL),
              let items = try? JSONDecoder().decode([LibraryItem].self, from: data)
        else { return }
        lock.lock()
        local = Dictionary(uniqueKeysWithValues: items.map { ($0._id, $0) })
        lock.unlock()
    }

    private func saveDisk() {
        guard let cacheURL else { return }
        lock.lock()
        let items = Array(local.values)
        lock.unlock()
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    private static func encodeJSONObject<T: Encodable>(_ value: T) throws -> Any {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data)
    }
}
