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

private struct IPTVCircuitBreakerSubmission {
    let event: IPTVCircuitBreakerEvent
    let origin: IPTVCircuitBreakerEventOrigin?
}

private enum IPTVCircuitBreakerPendingEvent {
    case reserved
    case cancelled
    case submitted(IPTVCircuitBreakerSubmission)
}

private final class IPTVCircuitBreakerState: @unchecked Sendable {
    private let lock = NSLock()
    private let clock: @Sendable () -> Date
    private let eventValidity: IPTVCircuitBreakerEventValidity
    private var failureThreshold: Int
    private var defaultCooldown: TimeInterval
    private var failures = 0
    private var openUntil: Date?
    private var lastReservedSequence: UInt64 = 0
    private var nextSequence: UInt64 = 1
    private var pending: [UInt64: IPTVCircuitBreakerPendingEvent] = [:]

    init(
        failureThreshold: Int,
        defaultCooldown: TimeInterval,
        now: @escaping @Sendable () -> Date,
        eventValidity: IPTVCircuitBreakerEventValidity
    ) {
        self.failureThreshold = failureThreshold
        self.defaultCooldown = defaultCooldown
        clock = now
        self.eventValidity = eventValidity
    }

    var failureThresholdValue: Int {
        get { lock.withLock { failureThreshold } }
        set { lock.withLock { failureThreshold = newValue } }
    }

    var defaultCooldownValue: TimeInterval {
        get { lock.withLock { defaultCooldown } }
        set { lock.withLock { defaultCooldown = newValue } }
    }

    func reserve() -> UInt64 {
        lock.withLock {
            lastReservedSequence += 1
            let sequence = lastReservedSequence
            pending[sequence] = .reserved
            return sequence
        }
    }

    func cancel(sequence: UInt64) {
        lock.withLock {
            guard sequence >= nextSequence,
                  let current = pending[sequence]
            else {
                return
            }
            switch current {
            case .reserved:
                pending[sequence] = .cancelled
            case .cancelled:
                break
            case .submitted:
                pending[sequence] = .submitted(
                    IPTVCircuitBreakerSubmission(event: .skip, origin: nil)
                )
            }
        }
    }

    func allowRequest() -> Bool {
        lock.withLock {
            if !pending.isEmpty { return false }
            let now = clock()
            if let openUntil, now < openUntil { return false }
            openUntil = nil
            return true
        }
    }

    func recordSuccess() {
        lock.withLock {
            recordSuccessLocked()
        }
    }

    func recordFailure(
        statusCode: Int?,
        retryAfter: TimeInterval?,
        forceOpen: Bool
    ) {
        lock.withLock {
            recordFailureLocked(
                statusCode: statusCode,
                retryAfter: retryAfter,
                forceOpen: forceOpen
            )
        }
    }

    func record(
        _ event: IPTVCircuitBreakerEvent,
        origin: IPTVCircuitBreakerEventOrigin?,
        sequence: UInt64
    ) {
        lock.withLock {
            submitLocked(event, origin: origin, sequence: sequence)
            drainLocked()
        }
    }

    func abandon(sequence: UInt64) {
        lock.withLock {
            guard sequence >= nextSequence,
                  let current = pending[sequence]
            else {
                return
            }
            switch current {
            case .reserved, .cancelled:
                pending[sequence] = .submitted(
                    IPTVCircuitBreakerSubmission(event: .skip, origin: nil)
                )
            case .submitted:
                break
            }
            drainLocked()
        }
    }

    private func submitLocked(
        _ event: IPTVCircuitBreakerEvent,
        origin: IPTVCircuitBreakerEventOrigin?,
        sequence: UInt64
    ) {
        guard sequence >= nextSequence else { return }
        if let current = pending[sequence] {
            if case .submitted = current { return }
        } else {
            lastReservedSequence = max(lastReservedSequence, sequence)
        }
        if case .cancelled = pending[sequence] {
            pending[sequence] = .submitted(
                IPTVCircuitBreakerSubmission(event: .skip, origin: nil)
            )
        } else {
            pending[sequence] = .submitted(
                IPTVCircuitBreakerSubmission(event: event, origin: origin)
            )
        }
    }

    private func drainLocked() {
        while let current = pending[nextSequence] {
            guard case .submitted(let submission) = current else { break }
            if let origin = submission.origin {
                eventValidity.withValidity(for: origin) { isCurrent in
                    applyLocked(isCurrent ? submission.event : .skip)
                }
            } else {
                applyLocked(submission.event)
            }
            pending.removeValue(forKey: nextSequence)
            nextSequence += 1
        }
    }

    private func applyLocked(_ event: IPTVCircuitBreakerEvent) {
        switch event {
        case .success:
            recordSuccessLocked()
        case .failure(let statusCode, let retryAfter, let forceOpen):
            recordFailureLocked(
                statusCode: statusCode,
                retryAfter: retryAfter,
                forceOpen: forceOpen
            )
        case .skip:
            break
        }
    }

    private func recordSuccessLocked() {
        failures = 0
        openUntil = nil
    }

    private func recordFailureLocked(
        statusCode: Int?,
        retryAfter: TimeInterval?,
        forceOpen: Bool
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

public actor IPTVCircuitBreaker {
    private let state: IPTVCircuitBreakerState

    public var failureThreshold: Int {
        get { state.failureThresholdValue }
        set { state.failureThresholdValue = newValue }
    }

    public var defaultCooldown: TimeInterval {
        get { state.defaultCooldownValue }
        set { state.defaultCooldownValue = newValue }
    }

    public init(
        failureThreshold: Int = 3,
        defaultCooldown: TimeInterval = 60,
        now: @escaping @Sendable () -> Date = { Date() },
        eventValidity: IPTVCircuitBreakerEventValidity = IPTVCircuitBreakerEventValidity()
    ) {
        state = IPTVCircuitBreakerState(
            failureThreshold: failureThreshold,
            defaultCooldown: defaultCooldown,
            now: now,
            eventValidity: eventValidity
        )
    }

    nonisolated public func reserveEvent() -> UInt64 {
        state.reserve()
    }

    nonisolated private func cancelEvent(sequence: UInt64) {
        state.cancel(sequence: sequence)
    }

    public func allowRequest() -> Bool {
        state.allowRequest()
    }

    public func recordSuccess() {
        state.recordSuccess()
    }

    public func record(sequencedEvent event: IPTVCircuitBreakerEvent, sequence: UInt64) {
        state.record(event, origin: nil, sequence: sequence)
    }

    public func record(
        sequencedEvent event: IPTVCircuitBreakerEvent,
        sequence: UInt64,
        origin: IPTVCircuitBreakerEventOrigin
    ) {
        state.record(event, origin: origin, sequence: sequence)
    }

    public func abandonEvent(sequence: UInt64) {
        state.abandon(sequence: sequence)
    }

    nonisolated public func enqueue(
        _ event: IPTVCircuitBreakerEvent,
        origin: IPTVCircuitBreakerEventOrigin
    ) -> Task<Void, Never> {
        enqueue(event, origin: origin, beforeSubmit: nil)
    }

    nonisolated func enqueue(
        _ event: IPTVCircuitBreakerEvent,
        origin: IPTVCircuitBreakerEventOrigin,
        beforeSubmit: (@Sendable () async -> Void)?
    ) -> Task<Void, Never> {
        let sequence = reserveEvent()
        return Task { [self] in
            await withTaskCancellationHandler {
                if let beforeSubmit { await beforeSubmit() }
                await record(sequencedEvent: event, sequence: sequence, origin: origin)
            } onCancel: { [self] in
                cancelEvent(sequence: sequence)
                Task { [self] in
                    await abandonEvent(sequence: sequence)
                }
            }
        }
    }

    /// `forceOpen` : message « max connections » sans code HTTP, ou trip explicite lecture.
    public func recordFailure(
        statusCode: Int?,
        retryAfter: TimeInterval?,
        forceOpen: Bool = false
    ) {
        state.recordFailure(
            statusCode: statusCode,
            retryAfter: retryAfter,
            forceOpen: forceOpen
        )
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
