import Foundation

/// Protections anti-ban obligatoires (annexe B.3). Les tests CI verrouillent ces invariants.
public enum IPTVPlayTrigger: Equatable, Sendable {
    case confirmedSelection
    case focusOrHover
}

public struct IPTVConnectionBarrier: Sendable {
    public var maxConnections: Int
    private var openStreams: Int = 0

    public init(maxConnections: Int = 1) {
        self.maxConnections = max(1, maxConnections)
    }

    public var activeStreams: Int { openStreams }

    /// Ouvre un créneau si `openStreams < maxConnections`. Ne reset pas le compteur :
    /// le plafond repose sur `close()` (ex. fin de lecture / zapping) et non sur un effacement abusif.
    public mutating func open(trigger: IPTVPlayTrigger) -> Bool {
        guard trigger == .confirmedSelection else { return false }
        guard openStreams < maxConnections else { return false }
        openStreams += 1
        return true
    }

    public mutating func close() {
        openStreams = max(0, openStreams - 1)
    }
}

public actor IPTVHostRateLimiter {
    private var lastRequest: [String: Date] = [:]
    public var minimumInterval: TimeInterval

    public init(minimumInterval: TimeInterval = 0.35) {
        self.minimumInterval = minimumInterval
    }

    public func waitIfNeeded(host: String) async {
        let now = Date()
        if let last = lastRequest[host] {
            let elapsed = now.timeIntervalSince(last)
            if elapsed < minimumInterval {
                let delay = minimumInterval - elapsed
                try? await Task.sleep(for: .seconds(delay))
            }
        }
        lastRequest[host] = Date()
    }
}

public actor IPTVEPGFetchGate {
    public var maxConcurrent: Int
    private var inFlight = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(maxConcurrent: Int = 2) {
        self.maxConcurrent = max(1, maxConcurrent)
    }

    public func acquire() async {
        if inFlight < maxConcurrent {
            inFlight += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
        inFlight += 1
    }

    public func release() {
        inFlight = max(0, inFlight - 1)
        if !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.resume()
        }
    }
}

public actor IPTVCircuitBreaker {
    public var failureThreshold: Int
    public var defaultCooldown: TimeInterval
    private var failures = 0
    private var openUntil: Date?

    public init(failureThreshold: Int = 3, defaultCooldown: TimeInterval = 60) {
        self.failureThreshold = failureThreshold
        self.defaultCooldown = defaultCooldown
    }

    public func allowRequest() -> Bool {
        if let openUntil, Date() < openUntil { return false }
        openUntil = nil
        return true
    }

    public func recordSuccess() {
        failures = 0
        openUntil = nil
    }

    public func recordFailure(statusCode: Int?, retryAfter: TimeInterval?) {
        if statusCode == 429 {
            openUntil = Date().addingTimeInterval(retryAfter ?? defaultCooldown)
            failures = failureThreshold
            return
        }
        failures += 1
        if failures >= failureThreshold {
            openUntil = Date().addingTimeInterval(retryAfter ?? defaultCooldown)
        }
    }
}

public struct IPTVEPGCachePolicy: Sendable {
    public var ttl: TimeInterval
    public var lastFetch: Date?

    public init(ttl: TimeInterval = 30 * 60, lastFetch: Date? = nil) {
        self.ttl = ttl
        self.lastFetch = lastFetch
    }

    /// Rafraîchir au retour au premier plan uniquement si le cache est périmé (sauf forçage manuel).
    public func shouldRefresh(now: Date = Date(), force: Bool, foregroundResume: Bool) -> Bool {
        if force { return true }
        if foregroundResume {
            guard let lastFetch else { return true }
            return now.timeIntervalSince(lastFetch) >= ttl
        }
        guard let lastFetch else { return true }
        return now.timeIntervalSince(lastFetch) >= ttl
    }

    public mutating func markedFetched(at date: Date = Date()) {
        lastFetch = date
    }
}

/// Session Xtream : ne pas se réauthentifier à chaque appel.
public struct XtreamSessionCache: Sendable {
    public var authenticatedAt: Date?
    public var ttl: TimeInterval
    public var serverBaseURL: URL?

    public init(ttl: TimeInterval = 30 * 60) {
        self.ttl = ttl
    }

    public var isFresh: Bool {
        guard let authenticatedAt else { return false }
        return Date().timeIntervalSince(authenticatedAt) < ttl
    }

    public mutating func markAuthenticated(base: URL) {
        authenticatedAt = Date()
        serverBaseURL = base
    }

    public mutating func invalidate() {
        authenticatedAt = nil
        serverBaseURL = nil
    }
}
