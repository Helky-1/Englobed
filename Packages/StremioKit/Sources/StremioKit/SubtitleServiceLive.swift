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

    /// Collecte les sous-titres de tous les addons compatibles et conserve les échecs :
    /// un succès vide (aucun sous-titre) reste distinct d'une erreur réseau/HTTP/décodage.
    /// Une erreur de sous-titres ne doit jamais empêcher la lecture.
    public func subtitles(type: String, id: String, addons: [InstalledAddon]) async -> SubtitleOutcome {
        let matching = addons.filter { $0.manifest.supports(resource: "subtitles", type: type, id: id) }
        guard !matching.isEmpty else {
            return SubtitleOutcome(subtitles: [], failures: [], queriedCount: 0, succeededCount: 0)
        }
        var collected: [StremioSubtitle] = []
        var failures: [AddonFailure] = []
        var succeededCount = 0
        await withTaskGroup(of: SubtitleFetchResult.self) { group in
            for addon in matching {
                group.addTask {
                    await self.fetch(addon: addon, type: type, id: id)
                }
            }
            for await result in group {
                switch result {
                case .success(let subs):
                    collected.append(contentsOf: subs)
                    succeededCount += 1
                case .failure(let failure):
                    failures.append(failure)
                }
            }
        }
        var seen = Set<String>()
        let deduped = collected.filter { seen.insert($0.url).inserted && $0.isHTTP }
        return SubtitleOutcome(
            subtitles: deduped,
            failures: failures,
            queriedCount: matching.count,
            succeededCount: succeededCount
        )
    }

    private enum SubtitleFetchResult: Sendable {
        case success([StremioSubtitle])
        case failure(AddonFailure)
    }

    private func fetch(addon: InstalledAddon, type: String, id: String) async -> SubtitleFetchResult {
        guard let url = AddonURLBuilder.subtitles(base: addon.baseURL, type: type, id: id) else {
            return .failure(AddonFailure(
                addonID: addon.id,
                addonName: addon.manifest.name,
                kind: .invalidURL,
                detail: "URL sous-titres invalide"
            ))
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeoutPerAddon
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
            let subs = try JSONDecoder().decode(SubtitlesResponse.self, from: data).subtitles.filter(\.isHTTP)
            return .success(subs)
        } catch {
            return .failure(AddonFailure.from(error, addonID: addon.id, addonName: addon.manifest.name))
        }
    }
}
