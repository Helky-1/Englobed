import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct LiveStreamService: StreamService, Sendable {
    private let session: URLSession
    private let timeout: TimeInterval

    /// Timeout par addon : Nuvio Sports hard-deadline ~15s + marge réseau.
    public init(session: URLSession = .shared, timeout: TimeInterval = 35) {
        self.session = session
        self.timeout = timeout
    }

    /// Démarre les fetches parallèles ; émet les options progressivement (l'appelant ouvre l'UI
    /// immédiatement), puis l'état terminal de chaque addon et `.finished` quand tous ont terminé.
    /// Une annulation termine le flux sans `.finished` — jamais une erreur affichable.
    public func streamEvents(type: String, id: String, addons: [InstalledAddon]) -> AsyncStream<StreamEvent> {
        AsyncStream { continuation in
            let task = Task {
                let matching = addons.filter { $0.manifest.supports(resource: "stream", type: type, id: id) }
                await withTaskGroup(of: Void.self) { group in
                    for addon in matching {
                        group.addTask {
                            await self.fetchAndEmit(addon: addon, type: type, id: id, continuation: continuation)
                        }
                    }
                    await group.waitForAll()
                }
                guard !Task.isCancelled else {
                    continuation.finish()
                    return
                }
                continuation.yield(.finished)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Collecte toutes les options (ordre = ordre addon, puis streams retournés), puis dédoublonne.
    /// Conservé pour les parcours de lecture rapide : les échecs y sont repliés sur une liste vide,
    /// qui retombe sur l'écran Versions (qui, lui, expose le détail via `streamEvents`).
    public func collect(type: String, id: String, addons: [InstalledAddon]) async -> [StreamOption] {
        var byAddon: [String: [StreamOption]] = [:]
        for await event in streamEvents(type: type, id: id, addons: addons) {
            if case .option(let option) = event {
                byAddon[option.addonID, default: []].append(option)
            }
        }
        var ordered: [StreamOption] = []
        for addon in addons {
            ordered.append(contentsOf: byAddon[addon.id] ?? [])
        }
        return StreamList.deduplicated(ordered)
    }

    private func fetchAndEmit(
        addon: InstalledAddon,
        type: String,
        id: String,
        continuation: AsyncStream<StreamEvent>.Continuation
    ) async {
        guard !Task.isCancelled else { return }
        let result = await fetch(addon: addon, type: type, id: id)
        guard !Task.isCancelled else { return }
        switch result {
        case .success(let options):
            if options.isEmpty {
                continuation.yield(.addonEmpty(addonID: addon.id, addonName: addon.manifest.name))
            } else {
                for option in options {
                    guard !Task.isCancelled else { return }
                    continuation.yield(.option(option))
                }
            }
        case .failure(let failure):
            // Une annulation n'est pas émise comme échec affichable : le flux se termine simplement.
            guard !failure.isCancellation else { return }
            continuation.yield(.addonFailed(failure))
        }
    }

    private enum StreamFetchResult: Sendable {
        case success([StreamOption])
        case failure(AddonFailure)
    }

    private func fetch(addon: InstalledAddon, type: String, id: String) async -> StreamFetchResult {
        guard let url = AddonURLBuilder.stream(base: addon.baseURL, type: type, id: id) else {
            return .failure(AddonFailure(
                addonID: addon.id,
                addonName: addon.manifest.name,
                kind: .invalidURL,
                detail: "URL stream invalide"
            ))
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        // Beaucoup d’addons (Nuvio inclus) attendent un UA client Stremio-like.
        if request.value(forHTTPHeaderField: "User-Agent") == nil {
            request.setValue("Stremio", forHTTPHeaderField: "User-Agent")
        }
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                return .failure(AddonFailure(
                    addonID: addon.id,
                    addonName: addon.manifest.name,
                    kind: .http,
                    detail: "HTTP \(status)"
                ))
            }
            let streams = try JSONDecoder().decode(StreamsResponse.self, from: data).streams
            // Aucune exclusion : url, externalUrl, ytId, infoHash — tout est listé.
            return .success(streams.map { raw in
                StreamOption(
                    addonID: addon.id,
                    addonName: addon.manifest.name,
                    stream: raw.resolvingPlayback(baseURL: addon.baseURL)
                )
            })
        } catch {
            return .failure(AddonFailure.from(error, addonID: addon.id, addonName: addon.manifest.name))
        }
    }
}
