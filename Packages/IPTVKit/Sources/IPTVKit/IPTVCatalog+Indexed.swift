import Foundation

extension IPTVCatalogService {
    /// Écrit le plist SWR **et** le SQLite indexé (best-effort sur l’indexé).
    func persistCatalogWithoutEPG(_ snapshot: IPTVCatalogSnapshot) async {
        var forDisk = snapshot
        forDisk.epgByChannel = [:]
        catalogDiskCache.save(forDisk)
        await writeIndexedCatalog(forDisk)
    }

    /// Remplit / rafraîchit le SQLite si absent ou fingerprint différent du snapshot servi.
    func ensureIndexedCatalog(_ snapshot: IPTVCatalogSnapshot) async {
        let expected = IPTVCatalogContentFingerprint.make(snapshot: snapshot)
        do {
            if let meta = try await indexedCatalog.meta(),
               meta.contentFingerprint == expected {
                return
            }
            await writeIndexedCatalog(snapshot)
        } catch {
            AppLog.warning("IPTVIndexed", "ensure meta failed")
            await writeIndexedCatalog(snapshot)
        }
    }

    func writeIndexedCatalog(_ snapshot: IPTVCatalogSnapshot) async {
        var forIndex = snapshot
        forIndex.epgByChannel = [:]
        do {
            try await indexedCatalog.replace(forIndex)
        } catch is CancellationError {
            // Annulation caller — pas d’alerte.
        } catch {
            AppLog.warning("IPTVIndexed", "replace failed")
        }
    }

    func clearIndexedCatalog() async {
        do {
            try await indexedCatalog.clear()
        } catch {
            AppLog.warning("IPTVIndexed", "clear failed")
        }
    }

    // MARK: - Lectures paginées (SQLite)

    /// Nombre de chaînes indexées (`nil` / `__all__` = total).
    public func indexedChannelCount(categoryId: String? = nil) async throws -> Int {
        try await indexedCatalog.channelCount(categoryId: categoryId)
    }

    /// Index absolu dans l’ordre catalogue / catégorie (SQLite).
    public func indexedAbsoluteIndex(id: String, categoryId: String? = nil) async throws -> Int? {
        try await indexedCatalog.absoluteIndex(id: id, categoryId: categoryId)
    }

    /// Page d’ids (plafond `IPTVIndexedCatalogStore.maximumPageChannels`).
    public func indexedChannelIds(
        categoryId: String? = nil,
        offset: Int = 0,
        limit: Int = IPTVIndexedCatalogStore.maximumPageChannels
    ) async throws -> [String] {
        try await indexedCatalog.channelIds(categoryId: categoryId, offset: offset, limit: limit)
    }

    /// Page de chaînes décodées (même bornes).
    public func indexedChannels(
        categoryId: String? = nil,
        offset: Int = 0,
        limit: Int = IPTVIndexedCatalogStore.maximumPageChannels
    ) async throws -> [IPTVChannel] {
        try await indexedCatalog.channels(categoryId: categoryId, offset: offset, limit: limit)
    }
}
