import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct LiveSubtitleService: SubtitleService, Sendable {
    private let session: URLSession
    public var timeoutPerAddon: TimeInterval

    public init(session: URLSession = .shared, timeoutPerAddon: TimeInterval = 2.5) {
        self.session = session
        self.timeoutPerAddon = timeoutPerAddon
    }

    public func subtitles(type: String, id: String, addons: [InstalledAddon]) async -> [StremioSubtitle] {
        var collected: [StremioSubtitle] = []
        await withTaskGroup(of: [StremioSubtitle].self) { group in
            for addon in addons where addon.manifest.supports(resource: "subtitles", type: type, id: id) {
                group.addTask {
                    await self.fetch(addon: addon, type: type, id: id)
                }
            }
            for await batch in group {
                collected.append(contentsOf: batch)
            }
        }
        var seen = Set<String>()
        return collected.filter { seen.insert($0.url).inserted && $0.isHTTP }
    }

    private func fetch(addon: InstalledAddon, type: String, id: String) async -> [StremioSubtitle] {
        guard let url = AddonURLBuilder.subtitles(base: addon.baseURL, type: type, id: id) else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeoutPerAddon
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return [] }
            return try JSONDecoder().decode(SubtitlesResponse.self, from: data).subtitles.filter(\.isHTTP)
        } catch {
            return []
        }
    }
}
