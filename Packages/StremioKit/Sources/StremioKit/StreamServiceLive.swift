import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct LiveStreamService: StreamService, Sendable {
    private let session: URLSession
    private let timeout: TimeInterval

    public init(session: URLSession = .shared, timeout: TimeInterval = 25) {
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
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return [] }
            let streams = try JSONDecoder().decode(StreamsResponse.self, from: data).streams
            // Ignore externalUrl / ytId for the playable list; keep torrent-only for greyed UI.
            return streams.compactMap { stream -> StreamOption? in
                if stream.ytId != nil || stream.externalUrl != nil { return nil }
                if !stream.isHTTPPlayable && stream.infoHash == nil { return nil }
                return StreamOption(addonID: addon.id, addonName: addon.manifest.name, stream: stream)
            }
        } catch {
            return []
        }
    }
}
