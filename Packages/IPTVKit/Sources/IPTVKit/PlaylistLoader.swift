import Foundation

/// Charge une playlist M3U distante avec rate-limit + coupe-circuit.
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
        try await loadText(url: url).channels
    }

    public func loadText(url: URL) async throws -> (channels: [IPTVChannel], text: String) {
        guard await breaker.allowRequest() else { throw IPTVError.circuitOpen }
        await rateLimiter.waitIfNeeded(host: url.host ?? url.absoluteString)
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            await breaker.recordFailure(statusCode: nil, retryAfter: nil)
            throw error
        }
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
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.decoding
        }
        let channels = await M3UParser.parseAsync(text)
        guard !channels.isEmpty else {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.emptyPlaylist
        }
        await breaker.recordSuccess()
        return (channels, text)
    }

    public func load(credentials: IPTVCredentials) async throws -> [IPTVChannel] {
        try await loadText(credentials: credentials).channels
    }

    public func loadText(credentials: IPTVCredentials) async throws -> (channels: [IPTVChannel], text: String) {
        guard credentials.kind == .m3u, let raw = credentials.playlistURL,
              let url = URL(string: raw) else {
            throw IPTVError.incompleteCredentials
        }
        return try await loadText(url: url)
    }
}
