import Foundation

/// Client Xtream Codes (`player_api.php`) avec rate-limit + coupe-circuit.
public actor XtreamClient {
    public let credentials: IPTVCredentials
    private let session: URLSession
    private let rateLimiter: IPTVHostRateLimiter
    private let breaker: IPTVCircuitBreaker
    private let epgDiskCache: IPTVEPGDiskCache
    private var sessionCache: XtreamSessionCache
    /// `nil` si un seul portail — failover séquentiel sinon.
    private let portalPool: IPTVPortalPool?

    public init(
        credentials: IPTVCredentials,
        session: URLSession = .shared,
        rateLimiter: IPTVHostRateLimiter = IPTVHostRateLimiter(),
        breaker: IPTVCircuitBreaker = IPTVCircuitBreaker(),
        sessionCache: XtreamSessionCache = XtreamSessionCache(),
        epgDiskCache: IPTVEPGDiskCache? = nil
    ) {
        self.credentials = credentials
        self.session = session
        self.rateLimiter = rateLimiter
        self.breaker = breaker
        self.sessionCache = sessionCache
        self.epgDiskCache = epgDiskCache ?? IPTVEPGDiskCache(credentials: credentials)
        let portals = credentials.resolvedPortalURLs()
        self.portalPool = portals.count > 1 ? IPTVPortalPool(portals: portals) : nil
    }

    public func authenticate(force: Bool = false) async throws -> XtreamAuthPayload {
        guard credentials.isComplete, credentials.kind == .xtream else { throw IPTVError.incompleteCredentials }
        if !force, sessionCache.isFresh, let base = sessionCache.serverBaseURL {
            // Réutilise la session fraîche : un ping léger n’est pas requis pour lister.
            _ = base
            return XtreamAuthPayload(user_info: nil, server_info: nil)
        }
        let payload: XtreamAuthPayload = try await get(action: nil)
        if let rewritten = Self.resolvedBase(from: payload.server_info, fallback: try? baseURL()) {
            sessionCache.markAuthenticated(base: rewritten)
        } else if let base = try? baseURL() {
            sessionCache.markAuthenticated(base: base)
        }
        return payload
    }

    public func liveCategories() async throws -> [IPTVCategory] {
        let rows: [XtreamCategoryDTO] = try await getJSONArray(action: "get_live_categories")
        return rows.map { IPTVCategory(id: $0.category_id.value, name: $0.category_name) }
    }

    public func liveStreams(categoryId: String? = nil) async throws -> [IPTVChannel] {
        var query: [String: String] = [:]
        if let categoryId { query["category_id"] = categoryId }
        let rows: [XtreamLiveDTO] = try await getJSONArray(action: "get_live_streams", extra: query)
        let logoBase = (try? effectiveBaseURL()) ?? (try? baseURL())
        // Ids stables = stream_id (pas l’index). Doublons → #2, #3… ; streamId API reste brut.
        var usedIds = Set<String>()
        usedIds.reserveCapacity(rows.count)
        return rows.map { row in
            let apiId = String(row.stream_id.value)
            let unique = Self.uniqueStableId(base: apiId, used: &usedIds)
            return IPTVChannel(
                id: unique,
                name: row.name,
                logoURL: IPTVLogoURL.resolve(row.stream_icon, relativeTo: logoBase),
                categoryId: row.category_id?.value,
                groupTitle: nil,
                streamURL: nil,
                epgChannelId: row.epg_channel_id,
                providerId: "",
                streamId: apiId
            )
        }
    }

    /// Même convention que M3U : base stable + suffixe local si collision.
    private static func uniqueStableId(base: String, used: inout Set<String>) -> String {
        var id = base
        var n = 2
        while used.contains(id) {
            id = "\(base)#\(n)"
            n += 1
        }
        used.insert(id)
        return id
    }

    /// Timeout de `get_short_epg` (now/next lecteur). Distinct du guide XMLTV.
    public static let shortEPGTimeout: TimeInterval = 8

    public func shortEPG(streamId: String, limit: Int = 4) async throws -> [IPTVEPGEntry] {
        struct Envelope: Decodable {
            let epg_listings: [XtreamEPGDTO]?
        }
        let envelope: Envelope = try await get(
            action: "get_short_epg",
            extra: ["stream_id": streamId, "limit": String(limit)],
            timeout: Self.shortEPGTimeout
        )
        return (envelope.epg_listings ?? []).compactMap { dto in
            guard let start = dto.startDate, let end = dto.endDate else { return nil }
            let title = dto.title.flatMap(Self.decodeBase64IfNeeded) ?? "Programme"
            let summary = dto.description.flatMap(Self.decodeBase64IfNeeded)
            return IPTVEPGEntry(
                id: "\(streamId)-\(Int(start.timeIntervalSince1970))",
                channelId: streamId,
                title: title,
                start: start,
                end: end,
                summary: summary
            )
        }
    }

    /// Guide XMLTV (`xmltv.php`) vers le fichier du cache disque. Le temporaire URLSession est déplacé avant le retour.
    public func xmltvDownload() async throws -> URL {
        guard await breaker.allowRequest() else { throw IPTVError.circuitOpen }
        let url = try xmltvURL()
        await rateLimiter.waitIfNeeded(host: url.host ?? "iptv")
        var request = URLRequest(url: url)
        request.timeoutInterval = 45
        let tempURL: URL
        let response: URLResponse
        do {
            (tempURL, response) = try await session.download(for: request)
        } catch {
            await breaker.recordFailure(statusCode: nil, retryAfter: nil)
            throw error
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let retryAfter = IPTVStreamBanSignal.retryAfter(from: response)
        if IPTVStreamBanSignal.isImmediateTripStatus(status) {
            try? FileManager.default.removeItem(at: tempURL)
            await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
            throw IPTVError.httpStatus(status)
        }
        guard (200..<300).contains(status) else {
            try? FileManager.default.removeItem(at: tempURL)
            await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
            throw IPTVError.httpStatus(status)
        }
        let destination = epgDiskCache.xmltvFileURL
        do {
            try IPTVEPGDiskCache.moveReplacement(from: tempURL, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw error
        }
        await breaker.recordSuccess()
        return destination
    }

    /// Charge le XMLTV en mémoire. Préférer `xmltvDownload()`.
    @available(*, deprecated, message: "Utiliser xmltvDownload()")
    public func xmltvData() async throws -> Data {
        let url = try await xmltvDownload()
        return try Data(contentsOf: url)
    }

    public func xmltvURL() throws -> URL {
        let base = try effectiveBaseURL()
        guard let user = credentials.username, let pass = credentials.password else {
            throw IPTVError.incompleteCredentials
        }
        var components = URLComponents(url: base.appending(path: "xmltv.php"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "username", value: user),
            URLQueryItem(name: "password", value: pass),
        ]
        guard let url = components.url else { throw IPTVError.invalidBaseURL }
        return url
    }

    /// URL live Xtream. `auto` et `ts` → `.ts` ; `hls` → `.m3u8`.
    /// User / pass = segments de chemin encodés (pas de query).
    public func livePlaybackURL(streamId: String, format: IPTVStreamFormat) throws -> URL {
        let base = try effectiveBaseURL()
        guard let user = credentials.username, let pass = credentials.password else {
            throw IPTVError.incompleteCredentials
        }
        let ext: String
        switch format {
        case .hls: ext = "m3u8"
        case .ts, .auto: ext = "ts"
        }
        return base
            .appending(path: "live")
            .appending(component: user)
            .appending(component: pass)
            .appending(component: "\(streamId).\(ext)")
    }

    /// Compat. Préférer `livePlaybackURL(streamId:format:)` (`auto` = TS).
    public func livePlaybackURL(streamId: String, hls: Bool = true) throws -> URL {
        try livePlaybackURL(streamId: streamId, format: hls ? .hls : .ts)
    }

    // MARK: - HTTP

    private func get<T: Decodable>(
        action: String?,
        extra: [String: String] = [:],
        timeout: TimeInterval = 20
    ) async throws -> T {
        try await withPortalFailover { base in
            try await getOnce(base: base, action: action, extra: extra, timeout: timeout)
        }
    }

    /// Listes Xtream non paginées : download → fichier temp → parse objet par objet
    /// (pas de `Data` JSON entier + `[T]` simultanés en pic).
    private func getJSONArray<T: Decodable>(
        action: String?,
        extra: [String: String] = [:],
        timeout: TimeInterval = 60
    ) async throws -> [T] {
        try await withPortalFailover { base in
            try await getJSONArrayOnce(base: base, action: action, extra: extra, timeout: timeout)
        }
    }

    private func withPortalFailover<T>(
        _ work: (URL) async throws -> T
    ) async throws -> T {
        let portals: [URL]
        if let portalPool {
            portals = await portalPool.orderedPortals()
        } else if let single = try? effectiveBaseURL() {
            portals = [single]
        } else {
            throw IPTVError.invalidBaseURL
        }
        var lastError: Error?
        for portal in portals {
            let started = Date()
            do {
                let value = try await work(portal)
                let rtt = Date().timeIntervalSince(started)
                if let portalPool {
                    await portalPool.recordSuccess(portal, rtt: rtt)
                }
                sessionCache.markAuthenticated(base: portal)
                return value
            } catch {
                lastError = error
                let status = (error as? IPTVError).flatMap { err -> Int? in
                    if case .httpStatus(let code) = err { return code }
                    return nil
                }
                if IPTVPortalPool.shouldFailOver(after: error, httpStatus: status),
                   let portalPool, portals.count > 1 {
                    await portalPool.recordFailure(portal)
                    continue
                }
                throw error
            }
        }
        throw lastError ?? IPTVError.invalidBaseURL
    }

    private func getOnce<T: Decodable>(
        base: URL,
        action: String?,
        extra: [String: String],
        timeout: TimeInterval
    ) async throws -> T {
        guard await breaker.allowRequest() else { throw IPTVError.circuitOpen }
        let url = try playerAPIURL(base: base, action: action, extra: extra)
        await rateLimiter.waitIfNeeded(host: url.host ?? url.absoluteString)
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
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
        do {
            let decoded = try JSONDecoder().decode(T.self, from: data)
            await breaker.recordSuccess()
            return decoded
        } catch {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.decoding
        }
    }

    private func getJSONArrayOnce<T: Decodable>(
        base: URL,
        action: String?,
        extra: [String: String],
        timeout: TimeInterval
    ) async throws -> [T] {
        guard await breaker.allowRequest() else { throw IPTVError.circuitOpen }
        let url = try playerAPIURL(base: base, action: action, extra: extra)
        await rateLimiter.waitIfNeeded(host: url.host ?? url.absoluteString)
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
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
        do {
            let decoded: [T] = try IPTVJSONArrayStream.decodeFile(at: tempURL)
            await breaker.recordSuccess()
            return decoded
        } catch {
            await breaker.recordFailure(statusCode: status, retryAfter: nil)
            throw IPTVError.decoding
        }
    }

    private func effectiveBaseURL() throws -> URL {
        if let cached = sessionCache.serverBaseURL { return cached }
        return try baseURL()
    }

    private func baseURL() throws -> URL {
        guard let url = credentials.resolvedPortalURLs().first else {
            throw IPTVError.invalidBaseURL
        }
        return url
    }

    private func playerAPIURL(base: URL, action: String?, extra: [String: String]) throws -> URL {
        guard let user = credentials.username, let pass = credentials.password else {
            throw IPTVError.incompleteCredentials
        }
        var components = URLComponents(url: base.appending(path: "player_api.php"), resolvingAgainstBaseURL: false)!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "username", value: user),
            URLQueryItem(name: "password", value: pass),
        ]
        if let action { items.append(URLQueryItem(name: "action", value: action)) }
        for (key, value) in extra.sorted(by: { $0.key < $1.key }) {
            items.append(URLQueryItem(name: key, value: value))
        }
        components.queryItems = items
        guard let url = components.url else { throw IPTVError.invalidBaseURL }
        return url
    }

    /// `server_info` annonce hôte / port / protocole réels (B.1).
    public static func resolvedBase(from info: XtreamAuthPayload.ServerInfo?, fallback: URL?) -> URL? {
        guard let info else { return fallback }
        let host = (info.url ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return fallback }
        let scheme = (info.server_protocol ?? fallback?.scheme ?? "http")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let https = scheme == "https"
        let portRaw = (https ? info.https_port : info.port)
            ?? info.port
            ?? (https ? "443" : "80")
        var components = URLComponents()
        components.scheme = https ? "https" : "http"
        components.host = host
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .split(separator: "/").first
            .map(String.init)
        if let port = Int(portRaw), !(https && port == 443), !(!https && port == 80) {
            components.port = port
        }
        return components.url ?? fallback
    }

    private static func decodeBase64IfNeeded(_ value: String) -> String {
        if let data = Data(base64Encoded: value), let text = String(data: data, encoding: .utf8), !text.isEmpty {
            return text
        }
        return value
    }
}

// MARK: - DTOs

public struct XtreamAuthPayload: Decodable, Sendable {
    public struct UserInfo: Decodable, Sendable {
        public var username: String?
        public var status: String?
        public var exp_date: String?
        public var max_connections: String?
        public var active_cons: String?
    }

    public struct ServerInfo: Decodable, Sendable {
        public var url: String?
        public var port: String?
        public var https_port: String?
        public var server_protocol: String?

        public init(
            url: String? = nil,
            port: String? = nil,
            https_port: String? = nil,
            server_protocol: String? = nil
        ) {
            self.url = url
            self.port = port
            self.https_port = https_port
            self.server_protocol = server_protocol
        }
    }

    public var user_info: UserInfo?
    public var server_info: ServerInfo?

    public init(user_info: UserInfo? = nil, server_info: ServerInfo? = nil) {
        self.user_info = user_info
        self.server_info = server_info
    }
}

struct XtreamCategoryDTO: Decodable {
    var category_id: FlexString
    var category_name: String

    enum CodingKeys: String, CodingKey {
        case category_id, category_name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category_id = try c.decode(FlexString.self, forKey: .category_id)
        category_name = try c.decode(String.self, forKey: .category_name)
    }
}

struct XtreamLiveDTO: Decodable {
    var num: Int?
    var name: String
    var stream_type: String?
    var stream_id: FlexInt
    var stream_icon: String?
    var epg_channel_id: String?
    var category_id: FlexString?
}

/// Panels Xtream envoient parfois ids en Int, parfois en String.
struct FlexString: Decodable {
    let value: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { value = s; return }
        if let i = try? c.decode(Int.self) { value = String(i); return }
        value = ""
    }
}

struct FlexInt: Decodable {
    let value: Int
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { value = i; return }
        if let s = try? c.decode(String.self), let i = Int(s) { value = i; return }
        value = 0
    }
}

struct XtreamEPGDTO: Decodable {
    var title: String?
    var description: String?
    var start: String?
    var end: String?
    var start_timestamp: String?
    var stop_timestamp: String?

    var startDate: Date? {
        if let start_timestamp, let t = TimeInterval(start_timestamp) { return Date(timeIntervalSince1970: t) }
        return parseXtreamDate(start)
    }

    var endDate: Date? {
        if let stop_timestamp, let t = TimeInterval(stop_timestamp) { return Date(timeIntervalSince1970: t) }
        return parseXtreamDate(end)
    }
}

private func parseXtreamDate(_ text: String?) -> Date? {
    guard let text, !text.isEmpty else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter.date(from: text)
}
