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
    private var diskDirty = false
    private var lastDiskSave: Date?
    private let cacheURL: URL?
    private let minPullInterval: TimeInterval = 30
    private let debounceDelay: TimeInterval = 2
    /// Évite de ré-encoder toute la bibliothèque à chaque tick de progression.
    private let diskSaveMinInterval: TimeInterval = 20

    /// Logs diagnostic (branchés sur AppLog côté TV). Ne jamais y mettre le jeton.
    public var diagnosticLog: (@Sendable (String) -> Void)?

    private var lastSyncErrorMessage: String?
    /// Dernière erreur de synchronisation cloud (pull/push), nil après un succès.
    /// Une annulation ou l'absence d'authKey (aucune sync nécessaire) n'est pas une erreur.
    public var lastSyncError: String? { lock.withLock { lastSyncErrorMessage } }

    public init(
        client: StremioHTTPClient = StremioHTTPClient(),
        authKeyProvider: @escaping @Sendable () -> String?,
        cacheDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
        diagnosticLog: (@Sendable (String) -> Void)? = nil
    ) {
        self.client = client
        self.authKeyProvider = authKeyProvider
        self.diagnosticLog = diagnosticLog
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
        lock.withLock {
            local.values
                // Règle officielle `is_in_continue_watching` : `(!removed || temp)` + progression
                // positive. Le garde `!isWatched` est conservé : EnglobeD garde `timeOffset =
                // duration` en fin de lecture (le core officiel le remet à zéro via
                // `mark_as_watched`), sans ce garde les titres terminés pollueraient le rail.
                .filter { (!$0.removed || $0.temp) && !$0.state.isWatched && $0.state.timeOffset > 0 }
                .sorted { ($0.state.lastWatched?.date ?? $0._mtime.date) > ($1.state.lastWatched?.date ?? $1._mtime.date) }
        }
    }

    /// Entrées bibliothèque (cœur / favoris Stremio), hors lignes retirées.
    public func libraryBoard() -> [LibraryItem] {
        lock.withLock {
            local.values
                .filter { !$0.removed }
                .sorted { ($0.state.lastWatched?.date ?? $0._mtime.date) > ($1.state.lastWatched?.date ?? $1._mtime.date) }
        }
    }

    public func item(id: String) -> LibraryItem? {
        lock.withLock { local[id] }
    }

    /// Résout une ligne bibliothèque malgré les préfixes divergents (`tt…` vs `tmdb:…`).
    /// Préfère l’entrée avec le plus d’épisodes vus, puis IMDb.
    public func item(matching ids: [String], nameHint: String? = nil) -> LibraryItem? {
        var candidates: [String] = []
        var seen = Set<String>()
        for raw in ids {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            for id in Self.expandedLibraryIDs(trimmed) where seen.insert(id).inserted {
                candidates.append(id)
            }
        }
        let needle = Self.normalizedTitle(nameHint)
        let hits: [LibraryItem] = lock.withLock {
            var found: [LibraryItem] = []
            var foundIDs = Set<String>()
            for id in candidates {
                if let hit = local[id], foundIDs.insert(hit._id).inserted {
                    found.append(hit)
                }
            }
            if found.isEmpty {
                // Ancre / video_id de la bitfield pointe vers un id candidat.
                for item in local.values {
                    guard foundIDs.insert(item._id).inserted else { continue }
                    if let video = item.state.video_id {
                        let series = StremioMeta.seriesID(fromEpisodeID: video)
                        if candidates.contains(series) || candidates.contains(video) {
                            found.append(item)
                            continue
                        }
                    }
                    if let parsed = WatchedBitfield.parse(item.state.watched) {
                        let series = StremioMeta.seriesID(fromEpisodeID: parsed.anchorVideoID)
                        if candidates.contains(series) || candidates.contains(parsed.anchorVideoID) {
                            found.append(item)
                        }
                    }
                }
            }
            // Crosswalk tt↔tmdb manquant : une seule série locale au même titre + bitfield.
            if found.isEmpty, let needle, !needle.isEmpty {
                let named = local.values.filter {
                    !$0.removed
                        && $0.type.caseInsensitiveCompare("series") == .orderedSame
                        && Self.normalizedTitle($0.name) == needle
                        && WatchedBitfield.watchedCount($0.state.watched) > 0
                }
                if named.count == 1, let only = named.first, foundIDs.insert(only._id).inserted {
                    found.append(only)
                }
            }
            return found
        }
        guard !hits.isEmpty else { return nil }
        // Plus de coches d’abord (S1 Stremio), puis clé IMDb.
        return hits.max { a, b in
            let ca = WatchedBitfield.watchedCount(a.state.watched)
            let cb = WatchedBitfield.watchedCount(b.state.watched)
            if ca != cb { return ca < cb }
            let aIMDb = Self.looksLikeIMDbLibraryID(a._id)
            let bIMDb = Self.looksLikeIMDbLibraryID(b._id)
            if aIMDb != bIMDb { return !aIMDb && bIMDb }
            return a._id < b._id
        }
    }

    private static func normalizedTitle(_ name: String?) -> String? {
        guard let name else { return nil }
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let kept = folded.filter { $0.isLetter || $0.isNumber }
        return kept.isEmpty ? nil : kept
    }

    private static func looksLikeIMDbLibraryID(_ id: String) -> Bool {
        let root = id.split(separator: ":").first.map(String.init) ?? id
        return root.lowercased().hasPrefix("tt") && root.count > 2
    }

    /// Ids canoniques + variantes `tt` / `tmdb:` pour une clé bibliothèque.
    public static func expandedLibraryIDs(_ id: String) -> [String] {
        var out: [String] = [id]
        let series = StremioMeta.seriesID(fromEpisodeID: id)
        if series != id { out.append(series) }
        if let imdb = LiveTMDBService.imdbID(from: id) {
            out.append(imdb)
        }
        if id.lowercased().hasPrefix("tmdb:") {
            let rest = String(id.dropFirst(5))
            if !rest.isEmpty { out.append(rest) }
        }
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }
    }

    /// Vide le cache mémoire + disque (logout / nouvel import de compte).
    public func clear() {
        lock.withLock {
            local.removeAll()
            lastFullPull = nil
            inFlightPull?.cancel()
            inFlightPull = nil
            for task in debounceTasks.values { task.cancel() }
            debounceTasks.removeAll()
            diskDirty = false
            lastDiskSave = nil
        }
        if let cacheURL {
            try? FileManager.default.removeItem(at: cacheURL)
        }
    }

    public func pull(force: Bool) async throws -> [LibraryItem] {
        if !force {
            let last = lock.withLock { lastFullPull }
            if let last, Date().timeIntervalSince(last) < minPullInterval {
                return continueWatching()
            }
        }

        // Déduplique les pulls concurrents sans data race sur `inFlightPull`.
        // Pas de `===` sur `Task` (Swift 6 / toolchain récente : pas class-constrained).
        enum PullSlot {
            case join(Task<[LibraryItem], Error>)
            case own(Task<[LibraryItem], Error>)
        }
        let slot: PullSlot = lock.withLock {
            if let existing = inFlightPull { return .join(existing) }
            let created = Task<[LibraryItem], Error> { try await self.performPull() }
            inFlightPull = created
            return .own(created)
        }
        switch slot {
        case .join(let task):
            return try await task.value
        case .own(let task):
            defer { lock.withLock { inFlightPull = nil } }
            return try await task.value
        }
    }

    public func push(_ changes: [LibraryItem]) async throws {
        // Sans authKey : aucune synchronisation nécessaire — ce n'est pas une erreur.
        guard let authKey = authKeyProvider(), !changes.isEmpty else { return }
        do {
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
            lock.withLock {
                for item in changes {
                    local[item._id] = item
                }
                diskDirty = true
                lastSyncErrorMessage = nil
            }
            saveDisk(force: true)
        } catch {
            recordSyncFailure(error, operation: "push")
            throw error
        }
    }

    public func recordProgress(item: LibraryItem, debounce: Bool) async {
        upsertLocal(item)
        if debounce {
            schedulePush(id: item._id)
            saveDisk(force: false)
        } else {
            // Pause / stop / actions explicites : flush disque immédiat.
            cancelDebounce(id: item._id)
            saveDisk(force: true)
            try? await push([item])
        }
    }

    /// Upsert mémoire + disque sans attendre le push cloud — pour que la fiche série
    /// voie `state.watched` dès le dismiss player (skip générique / stop).
    public func commitProgressLocally(_ item: LibraryItem) {
        upsertLocal(item)
        cancelDebounce(id: item._id)
        saveDisk(force: true)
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

    /// « Remove from Continue Watching » officiel = `RewindLibraryItem` (stremio-core,
    /// dispatché par stremio-web ContinueWatchingItem) : remet `state.timeOffset` à zéro
    /// sans toucher `removed`, `temp`, ni l'historique (`timesWatched`, bitfield `watched`,
    /// `flaggedWatched`, `video_id`, `duration`, `lastWatched`). La ligne reste dans la
    /// bibliothèque, le favori (`isFavorite = !removed`) est préservé, et le rewind est
    /// poussé tel quel au cloud — il n'est pas interprété comme une suppression.
    public func removeFromContinueWatching(_ item: LibraryItem) async {
        var updated = item
        updated._mtime = FlexibleDate(Date())
        updated.state.timeOffset = 0
        await recordProgress(item: updated, debounce: false)
    }

    // MARK: - Private

    private func performPull() async throws -> [LibraryItem] {
        guard let authKey = authKeyProvider() else { return continueWatching() }
        let remote: [LibraryItem]
        do {
            remote = try await client.postEnvelope(
                [LibraryItem].self,
                path: "api/datastoreGet",
                body: [
                    "authKey": authKey,
                    "collection": "libraryItem",
                    "ids": [String](),
                    "all": true,
                ]
            )
        } catch {
            recordSyncFailure(error, operation: "pull")
            throw error
        }
        lock.withLock { lastSyncErrorMessage = nil }

        var toPush: [LibraryItem] = []
        lock.withLock {
            for remoteItem in remote {
                switch LibraryMerge.resolve(local: local[remoteItem._id], remote: remoteItem) {
                case .takeRemote(let item):
                    // `removed && temp` : entrée temporaire officielle qui conserve une
                    // progression hors bibliothèque (règle `!removed || temp`) — ne pas la
                    // supprimer. Seul un retrait de bibliothèque franc supprime la ligne locale.
                    if item.removed && !item.temp {
                        local.removeValue(forKey: item._id)
                    } else {
                        local[item._id] = item
                    }
                case .pushLocal:
                    // Absorber `watched` remote avant push — sinon on écrase les coches Stremio.
                    if var localItem = local[remoteItem._id] {
                        localItem = LibraryMerge.absorbRemoteWatched(local: localItem, remote: remoteItem)
                        local[localItem._id] = localItem
                        toPush.append(localItem)
                    }
                case .keepLocal:
                    if let localItem = local[remoteItem._id] {
                        let healed = LibraryMerge.absorbRemoteWatched(local: localItem, remote: remoteItem)
                        if healed.state.watched != localItem.state.watched {
                            local[healed._id] = healed
                        }
                    }
                }
            }
            lastFullPull = Date()
            diskDirty = true
        }
        saveDisk(force: true)
        if !toPush.isEmpty {
            try? await push(toPush)
        }
        return continueWatching()
    }

    private func upsertLocal(_ item: LibraryItem) {
        lock.withLock {
            local[item._id] = item
            diskDirty = true
        }
    }

    private func schedulePush(id: String) {
        let task: Task<Void, Never> = Task { [weak self] in
            let delay = self?.debounceDelay ?? 2
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            let item = self.lock.withLock { self.local[id] }
            guard let item else { return }
            try? await self.push([item])
            self.lock.withLock {
                if self.debounceTasks[id] != nil {
                    self.debounceTasks[id] = nil
                }
            }
        }
        lock.withLock {
            debounceTasks[id]?.cancel()
            debounceTasks[id] = task
        }
    }

    private func cancelDebounce(id: String) {
        lock.withLock {
            debounceTasks[id]?.cancel()
            debounceTasks[id] = nil
        }
    }

    private func loadDisk() {
        guard let cacheURL, FileManager.default.fileExists(atPath: cacheURL.path) else { return }
        do {
            let data = try Data(contentsOf: cacheURL)
            let items = try JSONDecoder().decode([LibraryItem].self, from: data)
            lock.withLock {
                local = Dictionary(items.map { ($0._id, $0) }, uniquingKeysWith: { first, _ in first })
                diskDirty = false
                lastDiskSave = Date()
            }
        } catch {
            // Fichier corrompu : la bibliothèque locale serait sinon ignorée sans trace.
            diagnosticLog?("library disk load failed: \(error.localizedDescription)")
        }
    }

    private func saveDisk(force: Bool) {
        guard cacheURL != nil else { return }
        let snapshot: [LibraryItem]? = lock.withLock {
            guard diskDirty else { return nil }
            if !force, let last = lastDiskSave, Date().timeIntervalSince(last) < diskSaveMinInterval {
                return nil
            }
            diskDirty = false
            lastDiskSave = Date()
            return Array(local.values)
        }
        guard let snapshot, let cacheURL else { return }
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            // Ré-encoder au prochain save : ne pas perdre les modifications locales.
            lock.withLock { diskDirty = true }
            diagnosticLog?("library disk save failed: \(error.localizedDescription)")
        }
    }

    /// Rend un échec cloud visible sans changer les contrats : log + `lastSyncError`.
    /// Annulation ≠ échec. Aucun retry ajouté ici : le pull suivant réconcilie déjà
    /// les lignes locales plus récentes via `_mtime` (`.pushLocal`).
    private func recordSyncFailure(_ error: Error, operation: String) {
        if Task.isCancelled || error is CancellationError { return }
        let message: String
        if let api = error as? StremioAPIError {
            let code = api.code ?? 0
            let kind = (400..<500).contains(code) ? "définitif" : "temporaire"
            message = "library \(operation) failed (\(kind)): \(api.message ?? "HTTP \(code)")"
        } else {
            message = "library \(operation) failed (temporaire): \(error.localizedDescription)"
        }
        lock.withLock { lastSyncErrorMessage = message }
        diagnosticLog?(message)
    }

    private static func encodeJSONObject<T: Encodable>(_ value: T) throws -> Any {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data)
    }
}
