import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public final class LiveMetaService: MetaService, @unchecked Sendable {
    private let session: URLSession
    private let lock = NSLock()
    private var memory: [String: (meta: StremioMeta, at: Date)] = [:]
    private let ttl: TimeInterval = 3 * 60
    /// Parallel addon probes for series (bounded).
    private let seriesConcurrency = 3

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func clearCache() {
        lock.withLock { memory.removeAll() }
    }

    public func meta(type: String, id: String, addons: [InstalledAddon]) async throws -> StremioMeta {
        let key = "\(type):\(id)"
        if let cached = lock.withLock({ () -> StremioMeta? in
            guard let hit = memory[key], Date().timeIntervalSince(hit.at) < ttl else { return nil }
            return hit.meta
        }) {
            return cached
        }

        // Pour les séries, la bitfield `state.watched` est indexée sur l’ordre Cinemeta :
        // on privilégie la meta avec le plus d’épisodes (Cinemeta en tie-break), pas le 1er addon.
        let isSeries = type.caseInsensitiveCompare("series") == .orderedSame
        if !isSeries {
            for addon in addons where addon.manifest.supports(resource: "meta", type: type, id: id) {
                if let meta = await fetchMeta(type: type, id: id, addon: addon) {
                    lock.withLock { memory[key] = (meta, Date()) }
                    return meta
                }
            }
            throw StremioAPIError(message: "Fiche introuvable")
        }

        guard var best = await fetchBestSeriesMeta(id: id, addons: addons) else {
            throw StremioAPIError(message: "Fiche introuvable")
        }

        // Addon TMDB / autre préfixe : re-fetch via imdb_id pour aligner ids vidéo
        // sur la bitfield bibliothèque Stremio (presque toujours `tt…:S:E`).
        if let imdb = best.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !imdb.isEmpty,
           imdb != best.id {
            let imdbKey = "\(type):\(imdb)"
            if let cachedIMDB = lock.withLock({ () -> StremioMeta? in
                guard let hit = memory[imdbKey], Date().timeIntervalSince(hit.at) < ttl else { return nil }
                return hit.meta
            }) {
                best = cachedIMDB
            } else if let richer = await fetchBestSeriesMeta(id: imdb, addons: addons) {
                lock.withLock { memory[imdbKey] = (richer, Date()) }
                best = richer
            }
        }

        lock.withLock { memory[key] = (best, Date()) }
        return best
    }

    /// Meta série la mieux scorée — probes parallèles bornés, arrêt dès Cinemeta-quality.
    private func fetchBestSeriesMeta(id: String, addons: [InstalledAddon]) async -> StremioMeta? {
        let candidates = addons.filter { $0.manifest.supports(resource: "meta", type: "series", id: id) }
        guard !candidates.isEmpty else { return nil }

        // Cinemeta d’abord dans l’ordre pour un early-stop probable.
        let ordered = candidates.sorted { a, b in
            let ac = a.baseURL.lowercased().contains("cinemeta")
            let bc = b.baseURL.lowercased().contains("cinemeta")
            if ac != bc { return ac && !bc }
            return false
        }

        return await withTaskGroup(of: (Int, StremioMeta, Int)?.self) { group in
            var best: StremioMeta?
            var bestScore = -1
            var nextIndex = 0
            let cap = min(seriesConcurrency, ordered.count)

            func enqueue(_ index: Int) {
                guard index < ordered.count else { return }
                let addon = ordered[index]
                group.addTask {
                    guard let meta = await self.fetchMeta(type: "series", id: id, addon: addon) else { return nil }
                    let videos = meta.videos ?? []
                    let titledCount = videos.reduce(0) { partial, video in
                        partial + ((video.title?.isEmpty == false) ? 1 : 0)
                    }
                    let cinemetaBonus = addon.baseURL.lowercased().contains("cinemeta") ? 1_000 : 0
                    let score = videos.count * 10 + titledCount + cinemetaBonus
                    return (index, meta, score)
                }
            }

            for i in 0..<cap {
                enqueue(i)
                nextIndex = i + 1
            }

            for await result in group {
                guard let (_, meta, score) = result else {
                    if nextIndex < ordered.count {
                        enqueue(nextIndex)
                        nextIndex += 1
                    }
                    continue
                }
                if score > bestScore {
                    bestScore = score
                    best = meta
                }
                // Cinemeta avec épisodes titrés : assez bon — cancel le reste.
                if score >= 1_000, (meta.videos ?? []).contains(where: { $0.title?.isEmpty == false }) {
                    group.cancelAll()
                    break
                }
                if nextIndex < ordered.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }
            return best
        }
    }

    private func fetchMeta(type: String, id: String, addon: InstalledAddon) async -> StremioMeta? {
        guard let url = AddonURLBuilder.meta(base: addon.baseURL, type: type, id: id) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return nil }
            return try JSONDecoder().decode(MetaResponse.self, from: data).meta
        } catch {
            return nil
        }
    }
}
