import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension LiveTMDBService {
    // MARK: - Cache / HTTP

    func cachedDisplay(_ key: String) -> TMDBDisplay? {
        if let hit = lock.withLock({ memory[key] }) {
            return hit
        }
        guard let file = diskFile(key),
              let data = try? Data(contentsOf: file),
              let display = try? JSONDecoder().decode(TMDBDisplay.self, from: data)
        else { return nil }
        lock.withLock { memory[key] = display }
        return display
    }

    func storeDisplay(_ key: String, _ display: TMDBDisplay) {
        lock.withLock { memory[key] = display }
        if let file = diskFile(key), let data = try? JSONEncoder().encode(display) {
            try? data.write(to: file, options: .atomic)
        }
    }

    func cachedSeasonPosters(_ tmdbID: Int) -> [Int: URL]? {
        let key = "\(Self.seasonCachePrefix):\(tmdbID)"
        if let hit = lock.withLock({ seasonPosterMemory[tmdbID] }) {
            return hit
        }
        guard let file = diskFile(key),
              let data = try? Data(contentsOf: file),
              let map = try? JSONDecoder().decode([Int: URL].self, from: data)
        else { return nil }
        lock.withLock { seasonPosterMemory[tmdbID] = map }
        return map
    }

    func storeSeasonPosters(_ tmdbID: Int, _ map: [Int: URL]) {
        lock.withLock { seasonPosterMemory[tmdbID] = map }
        let key = "\(Self.seasonCachePrefix):\(tmdbID)"
        if let file = diskFile(key), let data = try? JSONEncoder().encode(map) {
            try? data.write(to: file, options: .atomic)
        }
    }

    func diskFile(_ key: String) -> URL? {
        guard let diskDir else { return nil }
        let name = Data(key.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return diskDir.appendingPathComponent(name + ".json")
    }

    func get<T: Decodable>(path: String, query: [String: String], token: String) async throws -> T {
        var components = URLComponents(url: Self.apiBase, resolvingAgainstBaseURL: false)!
        components.percentEncodedPath = path
        components.queryItems = query.isEmpty
            ? nil
            : query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw StremioAPIError(message: "URL TMDB invalide") }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        diag("HTTP \(status) \(path)")
        guard (200..<300).contains(status) else {
            if status == 401 {
                throw StremioAPIError(
                    message: "jeton TMDB invalide : utiliser le Read Access Token v4, pas la clé API v3",
                    code: 401
                )
            }
            throw StremioAPIError(message: "TMDB (\(status))", code: status)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
