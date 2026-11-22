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

    public func streams(type: String, id: String, addons: [InstalledAddon]) -> AsyncStream<StreamOption> {
        AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: [StreamOption].self) { group in
                    for addon in addons where addon.manifest.supports(resource: "stream", type: type, id: id) {
                        group.addTask {
                            await self.fetch(addon: addon, type: type, id: id)
                        }
                    }
                    for await batch in group {
                        for option in batch {
                            continuation.yield(option)
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Collect all options (order = addon order, then streams as returned), then dedupe.
    public func collect(type: String, id: String, addons: [InstalledAddon]) async -> [StreamOption] {
        var byAddon: [String: [StreamOption]] = [:]
        for await option in streams(type: type, id: id, addons: addons) {
            byAddon[option.addonID, default: []].append(option)
        }
        var ordered: [StreamOption] = []
        for addon in addons {
            ordered.append(contentsOf: byAddon[addon.id] ?? [])
        }
        return StreamList.deduplicated(ordered)
    }

    private func fetch(addon: InstalledAddon, type: String, id: String) async -> [StreamOption] {
        guard let url = AddonURLBuilder.stream(base: addon.baseURL, type: type, id: id) else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        // Beaucoup d’addons (Nuvio inclus) attendent un UA client Stremio-like.
        if request.value(forHTTPHeaderField: "User-Agent") == nil {
            request.setValue("Stremio", forHTTPHeaderField: "User-Agent")
        }
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return [] }
            let streams = try JSONDecoder().decode(StreamsResponse.self, from: data).streams
            // Aucune exclusion : url, externalUrl, ytId, infoHash — tout est listé.
            return streams.map { raw in
                StreamOption(
                    addonID: addon.id,
                    addonName: addon.manifest.name,
                    stream: raw.resolvingPlayback(baseURL: addon.baseURL)
                )
            }
        } catch {
            return []
        }
    }
}
