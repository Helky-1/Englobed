import Foundation

/// Charge une playlist M3U distante avec rate-limit + coupe-circuit.
/// Le corps est écrit dans un fichier temporaire puis parsé en flux (pas de `Data` / `String` complets).
public actor PlaylistLoader {
    private let session: URLSession
    private let rateLimiter: IPTVHostRateLimiter
    private let breaker: IPTVCircuitBreaker

    public init(
        session: URLSession = .shared,
        rateLimiter: IPTVHostRateLimiter = IPTVHostRateLimiter(),
        breaker: IPTVCircuitBreaker = IPTVCircuitBreaker()
    ) {
        self.session = session
        self.rateLimiter = rateLimiter
        self.breaker = breaker
    }

    public func load(url: URL) async throws -> [IPTVChannel] {
        try await loadPlaylist(url: url).channels
    }

    public func loadPlaylist(url: URL) async throws -> M3UParseResult {
        guard await breaker.allowRequest() else { throw IPTVError.circuitOpen }
        await rateLimiter.waitIfNeeded(host: url.host ?? url.absoluteString)
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let tempURL: URL
        let response: URLResponse
        do {
            (tempURL, response) = try await session.download(for: request)
        } catch {
            await breaker.recordFailure(statusCode: nil, retryAfter: nil)
            throw error
        }
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let retryAfter = IPTVStreamBanSignal.retryAfter(from: response)
        if IPTVStreamBanSignal.isImmediateTripStatus(status) {
            await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
            throw IPTVError.httpStatus(status)
        }
        guard (200..<300).contains(status) else {
            await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
            throw IPTVError.httpStatus(status)
        }
        // Refus anticipé si Content-Length dépasse le budget (évite parse inutile).
        if let http = response as? HTTPURLResponse,
           let length = http.value(forHTTPHeaderField: "Content-Length"),
           let bytes = Int(length),
           bytes > M3UParser.maximumBytes {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.playlistTooLarge
        }
        let parsed: M3UParseResult
        do {
            parsed = try await Task.detached(priority: .userInitiated) {
                try M3UParser.parse(contentsOf: tempURL)
            }.value
        } catch let error as IPTVError {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw error
        } catch {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.decoding
        }
        guard !parsed.channels.isEmpty else {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.emptyPlaylist
        }
        await breaker.recordSuccess()
        return parsed
    }

    public func load(credentials: IPTVCredentials) async throws -> [IPTVChannel] {
        try await loadPlaylist(credentials: credentials).channels
    }

    public func loadPlaylist(credentials: IPTVCredentials) async throws -> M3UParseResult {
        guard credentials.kind == .m3u, let raw = credentials.playlistURL,
              let url = URL(string: raw) else {
            throw IPTVError.incompleteCredentials
        }
        return try await loadPlaylist(url: url)
    }
}
