import Foundation

/// Client IntroDB : cache, dédup en vol, retry, cooldown 429.
public actor IntroDBClient {
    public static let shared = IntroDBClient()

    public static let baseURL = URL(string: "https://api.introdb.app/segments")!
    public static let retryDelayMs: UInt64 = 800
    public static let maxRetryAfter: TimeInterval = 60

    private let http: any IntroDBHTTPPerforming
    private let cache: IntroDBCache
    private var inFlight: [String: Task<RawOutcome, Never>] = [:]
    private var prefetchTasks: [String: Task<Void, Never>] = [:]
    private var prefetchGeneration: [String: UInt64] = [:]
    private var cooldownUntil: Date?
    private var clock: @Sendable () -> Date
    private var statsStorage = IntroDBStats()
    /// Résolutions IMDb externes (tmdb/kitsu/mal) — TTL via cache mémoire simple.
    private var imdbResolution: [String: (value: String?, at: Date)] = [:]
    private let resolutionTTL: TimeInterval = 7 * 24 * 60 * 60

    public var onLog: (@Sendable (String) -> Void)?

    public func setLog(_ handler: (@Sendable (String) -> Void)?) {
        onLog = handler
    }

    /// Résultat réseau/cache avant validation durée (partagé entre appels en vol).
    struct RawOutcome: Sendable {
        var segments: [IntroDBSegment]
        var source: IntroDBFetchSource
    }

    public struct FetchOutcome: Sendable {
        public var segments: [IntroDBSegment]
        public var source: IntroDBFetchSource
        public var rejected: Int

        public init(segments: [IntroDBSegment], source: IntroDBFetchSource, rejected: Int = 0) {
            self.segments = segments
            self.source = source
            self.rejected = rejected
        }
    }

    public init(
        http: any IntroDBHTTPPerforming = IntroDBURLSessionHTTP.makeEphemeral(),
        cache: IntroDBCache = IntroDBCache(),
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.http = http
        self.cache = cache
        self.clock = clock
    }

    public func setClock(_ clock: @escaping @Sendable () -> Date) {
        self.clock = clock
        cache.setClock(clock)
    }

    public func stats() -> IntroDBStats { statsStorage }

    public func resetStats() { statsStorage = IntroDBStats() }

    /// Vide cache mémoire/disque IntroDB + résolutions IMDb en mémoire.
    public func clearCache() {
        cache.clear()
        imdbResolution.removeAll()
        cancelInFlight()
    }

    public var isCoolingDown: Bool {
        if let until = cooldownUntil, clock() < until { return true }
        return false
    }

    /// Prefetch non bloquant (remplit le cache). Une tâche par clé, l’ancienne est annulée.
    public func prefetch(_ query: IntroDBQuery, duration: Double? = nil) {
        let key = query.cacheKey
        let generation = (prefetchGeneration[key] ?? 0) &+ 1
        prefetchGeneration[key] = generation
        prefetchTasks[key]?.cancel()
        prefetchTasks[key] = Task {
            _ = await self.fetch(query, duration: duration)
            await self.dropPrefetch(key, generation: generation)
        }
    }

    private func dropPrefetch(_ key: String, generation: UInt64) {
        guard prefetchGeneration[key] == generation else { return }
        prefetchTasks[key] = nil
        prefetchGeneration[key] = nil
    }

    /// Annule les tâches en vol (changement de contenu / fermeture lecteur).
    public func cancelInFlight(keeping keys: Set<String> = []) {
        let doomed = inFlight.filter { !keys.contains($0.key) }
        for (key, task) in doomed {
            task.cancel()
            inFlight[key] = nil
        }
        let prefetchDoomed = prefetchTasks.filter { !keys.contains($0.key) }
        for (key, task) in prefetchDoomed {
            task.cancel()
            prefetchTasks[key] = nil
            prefetchGeneration[key] = nil
        }
    }

    public func fetch(_ query: IntroDBQuery, duration: Double? = nil) async -> FetchOutcome {
        let key = query.cacheKey
        let raw: RawOutcome
        if let cached = cache.get(key, now: clock()) {
            statsStorage.cacheHits += 1
            raw = RawOutcome(segments: cached.segments, source: cached.source)
        } else {
            statsStorage.cacheMisses += 1
            if let existing = inFlight[key] {
                raw = await existing.value
            } else {
                let task = Task<RawOutcome, Never> {
                    await self.performNetwork(query: query)
                }
                inFlight[key] = task
                raw = await task.value
                inFlight[key] = nil
            }
        }
        return finish(raw, key: key, duration: duration)
    }

    private func finish(_ raw: RawOutcome, key: String, duration: Double?) -> FetchOutcome {
        let validated = IntroDBValidate.normalize(raw.segments, duration: duration)
        if raw.source == .network || raw.source == .memoryCache || raw.source == .diskCache {
            statsStorage.validationRejects += validated.rejected
            logWarnings(validated.warnings, key: key)
            logLookup(key: key, source: raw.source, count: validated.segments.count, rejected: validated.rejected)
        }
        return FetchOutcome(segments: validated.segments, source: raw.source, rejected: validated.rejected)
    }

    public enum ResolutionHit: Sendable, Equatable {
        case miss
        case hit(String?)
    }

    /// Cache une résolution IMDb externe (`tmdb:550` → `tt…`).
    public func cachedIMDbResolution(for externalKey: String) -> ResolutionHit {
        guard let entry = imdbResolution[externalKey] else { return .miss }
        guard clock().timeIntervalSince(entry.at) < resolutionTTL else {
            imdbResolution[externalKey] = nil
            return .miss
        }
        return .hit(entry.value)
    }

    public func storeIMDbResolution(for externalKey: String, imdb: String?) {
        imdbResolution[externalKey] = (imdb, clock())
    }

    // MARK: - Network

    private func performNetwork(query: IntroDBQuery) async -> RawOutcome {
        if let until = cooldownUntil, clock() < until {
            log("introdb cooldown active for \(query.cacheKey)")
            return RawOutcome(segments: [], source: .none)
        }

        do {
            let (status, data, headers) = try await requestOnce(query: query)
            if status == 429 {
                statsStorage.rateLimited429 += 1
                applyRetryAfter(headers)
                log("introdb 429 key=\(query.cacheKey)")
                return RawOutcome(segments: [], source: .none)
            }
            if (400..<500).contains(status) {
                // 404 / autres 4xx → vide, cache négatif, pas de retry.
                statsStorage.empty404 += 1
                cache.put(query.cacheKey, segments: [], isEmpty: true, now: clock())
                return RawOutcome(segments: [], source: .network)
            }
            if status >= 500 {
                // Une retry déjà faite dans requestWithRetry ; ne pas cacher.
                statsStorage.errors += 1
                return RawOutcome(segments: [], source: .none)
            }
            guard (200..<300).contains(status) else {
                statsStorage.errors += 1
                return RawOutcome(segments: [], source: .none)
            }

            // Cache le décodage brut ; la validation (durée, ms/s) se fait à chaque lecture.
            let decoded = (try? IntroDBDecode.decode(data)) ?? []
            if decoded.isEmpty {
                statsStorage.empty404 += 1
                cache.put(query.cacheKey, segments: [], isEmpty: true, now: clock())
                return RawOutcome(segments: [], source: .network)
            }

            cache.put(query.cacheKey, segments: decoded, isEmpty: false, now: clock())
            statsStorage.networkOK += 1
            return RawOutcome(segments: decoded, source: .network)
        } catch is CancellationError {
            return RawOutcome(segments: [], source: .none)
        } catch {
            statsStorage.errors += 1
            log("introdb network error key=\(query.cacheKey)")
            return RawOutcome(segments: [], source: .none)
        }
    }

    private func requestOnce(query: IntroDBQuery) async throws -> (Int, Data, [AnyHashable: Any]) {
        try await requestWithRetry(query: query, allowRetry: true)
    }

    private func requestWithRetry(query: IntroDBQuery, allowRetry: Bool) async throws -> (Int, Data, [AnyHashable: Any]) {
        guard var components = URLComponents(url: Self.baseURL, resolvingAgainstBaseURL: false) else {
            throw URLError(.badURL)
        }
        components.queryItems = query.queryItems
        guard let url = components.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await http.data(for: request)
            let httpResponse = response as? HTTPURLResponse
            let status = httpResponse?.statusCode ?? 0
            let headers = httpResponse?.allHeaderFields ?? [:]

            if allowRetry, shouldRetry(status: status, error: nil) {
                try await Task.sleep(for: .milliseconds(Self.retryDelayMs))
                try Task.checkCancellation()
                return try await requestWithRetry(query: query, allowRetry: false)
            }
            return (status, data, headers)
        } catch {
            if allowRetry, shouldRetry(status: 0, error: error) {
                try await Task.sleep(for: .milliseconds(Self.retryDelayMs))
                try Task.checkCancellation()
                return try await requestWithRetry(query: query, allowRetry: false)
            }
            throw error
        }
    }

    private func shouldRetry(status: Int, error: Error?) -> Bool {
        if status >= 500 { return true }
        guard let error else { return false }
        if error is CancellationError { return false }
        let urlError = error as? URLError
        switch urlError?.code {
        case .timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost:
            return true
        default:
            return false
        }
    }

    private func applyRetryAfter(_ headers: [AnyHashable: Any]) {
        let raw = (headers["Retry-After"] as? String)
            ?? (headers["retry-after"] as? String)
        let seconds: TimeInterval
        if let raw, let value = TimeInterval(raw) {
            seconds = min(max(value, 0), Self.maxRetryAfter)
        } else {
            seconds = 30
        }
        cooldownUntil = clock().addingTimeInterval(seconds)
        log("introdb cooldown \(Int(seconds))s")
    }

    private func logLookup(key: String, source: IntroDBFetchSource, count: Int, rejected: Int) {
        log("introdb key=\(key) source=\(source.rawValue) segments=\(count) rejected=\(rejected)")
    }

    private func logWarnings(_ warnings: [String], key: String) {
        for warning in warnings {
            log("introdb warn key=\(key) \(warning)")
        }
    }

    private func log(_ message: String) {
        onLog?(message)
    }
}
