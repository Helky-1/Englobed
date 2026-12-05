import Foundation

/// Protections anti-ban obligatoires (annexe B.3). Les tests CI verrouillent ces invariants.
///
/// - **Barrière** : plafond de flux simultanés (`max_connections` Xtream, sinon 1). Un `close()`
///   laisse le créneau en **grâce** (`releaseGrace`, défaut 1 s) car beaucoup de panels gardent
///   la connexion côté serveur ; `open` attend plutôt qu’échouer tant qu’un créneau en grâce
///   va se libérer. Si l’ouverture répond quand même « max connections », une seule reprise
///   après 3 s au total (`IPTVMaxConnectionRetry`). Horloge injectable (`now`) pour les tests.
/// - **Triggers** : seule une sélection confirmée ouvre un flux (`focusOrHover` refusé).
/// - **Coupe-circuit** : un breaker par provider ; 429 / 509 / 403 ou message « max connections »
///   ouvrent immédiatement (cooldown `Retry-After` ou 60 s) ; `recordSuccess` réarme.
/// - **Zapping** : debounce 400 ms (dernière sélection seule) + fermer le flux courant avant d’ouvrir.
/// - Rate-limit hôte (~0,35 s), EPG gate (concurrence bornée), cache EPG TTL (pas de refresh
///   foreground si frais), session Xtream réutilisée.
public enum IPTVPlayTrigger: Equatable, Sendable {
    case confirmedSelection
    case focusOrHover
}

public struct IPTVConnectionBarrier: @unchecked Sendable {
    public var maxConnections: Int
    /// Délai après `close()` avant qu’un créneau soit réutilisable (défaut 1 s).
    public var releaseGrace: TimeInterval
    private var openStreams: Int = 0
    /// Échéances des créneaux encore retenus côté provider après fermeture locale.
    private var graceUntil: [Date] = []
    private let clock: () -> Date

    public init(
        maxConnections: Int = 1,
        releaseGrace: TimeInterval = 1,
        now: @escaping () -> Date = { Date() }
    ) {
        self.maxConnections = max(1, maxConnections)
        self.releaseGrace = max(0, releaseGrace)
        self.clock = now
    }

    public var activeStreams: Int { openStreams }

    /// Créneaux comptés contre le plafond (flux ouverts + grâce non expirée).
    public func heldSlots(now: Date? = nil) -> Int {
        let t = now ?? clock()
        return openStreams + graceUntil.filter { $0 > t }.count
    }

    /// Ouvre un créneau si `heldSlots < maxConnections`. Ne reset pas le compteur :
    /// le plafond repose sur `close()` (ex. fin de lecture / zapping) et non sur un effacement abusif.
    public mutating func open(trigger: IPTVPlayTrigger, now: Date? = nil) -> Bool {
        let t = now ?? clock()
        guard trigger == .confirmedSelection else { return false }
        pruneGrace(now: t)
        guard openStreams + graceUntil.count < maxConnections else { return false }
        openStreams += 1
        return true
    }

    public mutating func close(now: Date? = nil) {
        let t = now ?? clock()
        guard openStreams > 0 else { return }
        openStreams -= 1
        if releaseGrace > 0 {
            graceUntil.append(t.addingTimeInterval(releaseGrace))
        }
    }

    /// Secondes avant qu’un créneau se libère (`0` si déjà libre). `nil` si tous les créneaux
    /// sont des flux réellement ouverts (il faut un `close()`).
    public mutating func secondsUntilAvailable(now: Date? = nil) -> TimeInterval? {
        let t = now ?? clock()
        pruneGrace(now: t)
        if openStreams + graceUntil.count < maxConnections { return 0 }
        guard let earliest = graceUntil.min() else { return nil }
        return max(0, earliest.timeIntervalSince(t))
    }

    private mutating func pruneGrace(now: Date) {
        graceUntil.removeAll { $0 <= now }
    }
}

/// Créneau de lecture apparié à la barrière.
///
/// Invariants :
/// - `begin` / `didOpen` et `end` sont appariés. `holdsSlot` n’est vrai qu’entre un `didOpen` et le `end` qui libère.
/// - Si `holdsSlot` et le provider est déjà celui demandé, `begin` renvoie `.alreadyHeld` :
///   l’appelant ne doit pas ouvrir un second créneau (repli HLS, retry sur le flux courant).
/// - `end` sans créneau tenu retourne `nil` (pas de second `close`).
public struct IPTVPlaybackLease: Equatable, Sendable {
    public private(set) var providerId: String?
    public private(set) var holdsSlot: Bool

    public init() {
        providerId = nil
        holdsSlot = false
    }

    public enum Begin: Equatable, Sendable {
        case needsOpen
        case alreadyHeld
    }

    public func begin(providerId: String) -> Begin {
        if holdsSlot, self.providerId == providerId { return .alreadyHeld }
        return .needsOpen
    }

    /// À appeler seulement après un `open` barrière réussi.
    public mutating func didOpen(providerId: String) {
        self.providerId = providerId
        holdsSlot = true
    }

    /// Provider à `close`, ou `nil` si aucun créneau n’était tenu.
    public mutating func end() -> String? {
        guard holdsSlot, let providerId else {
            holdsSlot = false
            self.providerId = nil
            return nil
        }
        holdsSlot = false
        self.providerId = nil
        return providerId
    }
}

/// Une seule reprise quand l’ouverture répond « max connections » alors que la grâce (1 s)
/// n’a pas suffi au panel. L’attente est de 3 s au total depuis le `close`.
public enum IPTVMaxConnectionRetry: Sendable {
    public static let totalWait: TimeInterval = 3

    public static func allowsAnotherAttempt(previousAttempts: Int) -> Bool {
        previousAttempts == 0
    }

    public static func remainingWait(elapsedSinceRelease: TimeInterval) -> TimeInterval {
        max(0, totalWait - elapsedSinceRelease)
    }
}

/// Debounce zapping : seule la dernière sélection après `delay` ouvre un flux.
public struct IPTVZapDebounce: Sendable {
    public static let delay: TimeInterval = 0.4

    /// `true` si `generation` est toujours la dernière (après l’attente debounce).
    public static func shouldOpen(generation: UInt64, latest: UInt64) -> Bool {
        generation == latest
    }
}

/// Signaux d’ouverture de flux qui doivent triper le coupe-circuit provider.
public struct IPTVStreamBanSignal: Sendable, Equatable {
    public var statusCode: Int?
    public var retryAfter: TimeInterval?
    public var isMaxConnections: Bool

    public init(statusCode: Int?, retryAfter: TimeInterval? = nil, isMaxConnections: Bool = false) {
        self.statusCode = statusCode
        self.retryAfter = retryAfter
        self.isMaxConnections = isMaxConnections
    }

    /// Classifie une erreur d’ouverture (HTTP ou message moteur / panel).
    public static func classify(
        statusCode: Int? = nil,
        message: String? = nil,
        retryAfter: TimeInterval? = nil
    ) -> IPTVStreamBanSignal? {
        if let statusCode, Self.isImmediateTripStatus(statusCode) {
            return IPTVStreamBanSignal(statusCode: statusCode, retryAfter: retryAfter)
        }
        let text = (message ?? "").lowercased()
        if Self.isMaxConnectionsMessage(text) {
            return IPTVStreamBanSignal(statusCode: statusCode, retryAfter: retryAfter, isMaxConnections: true)
        }
        if let extracted = Self.extractHTTPStatus(from: text), Self.isImmediateTripStatus(extracted) {
            return IPTVStreamBanSignal(statusCode: extracted, retryAfter: retryAfter)
        }
        return nil
    }

    public static func isImmediateTripStatus(_ code: Int) -> Bool {
        code == 429 || code == 509 || code == 403
    }

    public static func isMaxConnectionsMessage(_ message: String) -> Bool {
        let text = message.lowercased()
        return text.contains("max connection")
            || text.contains("maximum connection")
            || text.contains("too many connection")
            || text.contains("connection limit")
    }

    public static func extractHTTPStatus(from message: String) -> Int? {
        let patterns = [
            #"\b(?:http\s*)?([45]\d{2})\b"#,
            #"status(?:\s*code)?\s*[:=]?\s*([45]\d{2})"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(message.startIndex..<message.endIndex, in: message)
            if let match = regex.firstMatch(in: message, options: [], range: range),
               match.numberOfRanges > 1,
               let codeRange = Range(match.range(at: 1), in: message),
               let code = Int(message[codeRange]) {
                return code
            }
        }
        return nil
    }

    /// Parse `Retry-After` (secondes) depuis une réponse HTTP.
    public static func retryAfter(from response: URLResponse?) -> TimeInterval? {
        guard let http = response as? HTTPURLResponse,
              let raw = http.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
              let seconds = TimeInterval(raw), seconds >= 0 else { return nil }
        return seconds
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
    private let clock: @Sendable () -> Date

    public init(
        failureThreshold: Int = 3,
        defaultCooldown: TimeInterval = 60,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.failureThreshold = failureThreshold
        self.defaultCooldown = defaultCooldown
        self.clock = now
    }

    public func allowRequest() -> Bool {
        let t = clock()
        if let openUntil, t < openUntil { return false }
        openUntil = nil
        return true
    }

    public func recordSuccess() {
        failures = 0
        openUntil = nil
    }

    /// `forceOpen` : message « max connections » sans code HTTP, ou trip explicite lecture.
    public func recordFailure(
        statusCode: Int?,
        retryAfter: TimeInterval?,
        forceOpen: Bool = false
    ) {
        let cooldown = retryAfter ?? defaultCooldown
        let tripNow = forceOpen
            || (statusCode.map { IPTVStreamBanSignal.isImmediateTripStatus($0) } ?? false)
        if tripNow {
            openUntil = clock().addingTimeInterval(cooldown)
            failures = failureThreshold
            return
        }
        failures += 1
        if failures >= failureThreshold {
            openUntil = clock().addingTimeInterval(cooldown)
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

/// Backoff après échec XMLTV : 5 min, ×2, plafond 30 min. `force` ne consulte pas l’échéance.
struct IPTVEPGRetryBackoff: Sendable, Equatable {
    static let initialDelay: TimeInterval = 5 * 60
    static let maximumDelay: TimeInterval = 30 * 60

    private(set) var nextDelay: TimeInterval
    private(set) var notBefore: Date?

    init() {
        nextDelay = Self.initialDelay
        notBefore = nil
    }

    mutating func recordFailure(now: Date) {
        let delay = nextDelay
        notBefore = now.addingTimeInterval(delay)
        nextDelay = min(delay * 2, Self.maximumDelay)
    }

    mutating func recordSuccess() {
        notBefore = nil
        nextDelay = Self.initialDelay
    }

    func shouldSkip(now: Date, force: Bool) -> Bool {
        if force { return false }
        guard let notBefore else { return false }
        return now < notBefore
    }

    /// Minutes restantes avant le prochain essai XMLTV (arrondi supérieur). `nil` si pas en backoff.
    func retryMinutesRemaining(now: Date = Date()) -> Int? {
        guard let notBefore else { return nil }
        let seconds = notBefore.timeIntervalSince(now)
        guard seconds > 0 else { return nil }
        return Int((seconds / 60).rounded(.up))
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
