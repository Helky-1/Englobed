import Foundation

/// Santé / latence des URLs portail Xtream (primaire + secours).
///
/// - Warm / ranking : RTT croissant, hystérésis sur le préféré.
/// - Failover lecture API / playlist : **séquentiel**, jamais de courses multi-stream.
/// - Pas de failover sur auth (401/403), rate-limit, 404.
public actor IPTVPortalPool {
    public struct ProbeResult: Sendable {
        public let portal: URL
        public let rtt: TimeInterval?
        public let failed: Bool

        public init(portal: URL, rtt: TimeInterval?, failed: Bool) {
            self.portal = portal
            self.rtt = rtt
            self.failed = failed
        }
    }

    private struct PortalHealth {
        var measuredRTT: TimeInterval?
        var degradedUntil: TimeInterval?
        var lastFailedAt: TimeInterval?
    }

    public static let defaultCooldownSeconds: TimeInterval = 60
    public static let preferredHysteresisSeconds: TimeInterval = 0.025

    public let portals: [URL]
    private let cooldownSeconds: TimeInterval
    private let uptime: @Sendable () -> TimeInterval
    private var health: [URL: PortalHealth] = [:]
    private var preferredPortal: URL?

    public init(
        portals: [URL],
        cooldownSeconds: TimeInterval = IPTVPortalPool.defaultCooldownSeconds,
        uptime: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        precondition(!portals.isEmpty)
        self.portals = portals
        self.cooldownSeconds = cooldownSeconds
        self.uptime = uptime
    }

    public var hasAlternates: Bool { portals.count > 1 }

    public func activePortal() -> URL {
        orderedPortals().first ?? portals[0]
    }

    public func orderedPortals() -> [URL] {
        guard portals.count > 1 else { return portals }
        let now = uptime()
        var measuredHealthy: [(portal: URL, rtt: TimeInterval, order: Int)] = []
        var unmeasuredHealthy: [(portal: URL, order: Int)] = []
        var degraded: [(portal: URL, failedAt: TimeInterval, order: Int)] = []

        for (order, portal) in portals.enumerated() {
            let entry = health[portal]
            if let until = entry?.degradedUntil, until > now {
                degraded.append((portal, entry?.lastFailedAt ?? 0, order))
            } else if let rtt = entry?.measuredRTT {
                measuredHealthy.append((portal, rtt, order))
            } else {
                unmeasuredHealthy.append((portal, order))
            }
        }

        measuredHealthy.sort { lhs, rhs in
            if lhs.rtt != rhs.rtt { return lhs.rtt < rhs.rtt }
            return lhs.order < rhs.order
        }

        var ordered: [URL] = measuredHealthy.map(\.portal) + unmeasuredHealthy.map(\.portal)

        if let preferred = preferredPortal, let prefIndex = ordered.firstIndex(of: preferred), prefIndex > 0 {
            if let prefRTT = health[preferred]?.measuredRTT,
               let bestRTT = measuredHealthy.first?.rtt {
                if prefRTT - bestRTT <= Self.preferredHysteresisSeconds {
                    ordered.remove(at: prefIndex)
                    ordered.insert(preferred, at: 0)
                }
            } else if measuredHealthy.isEmpty {
                ordered.remove(at: prefIndex)
                ordered.insert(preferred, at: 0)
            }
        }

        degraded.sort { lhs, rhs in
            if lhs.failedAt != rhs.failedAt { return lhs.failedAt < rhs.failedAt }
            return lhs.order < rhs.order
        }
        ordered += degraded.map(\.portal)
        return ordered
    }

    public func recordSuccess(_ portal: URL, rtt: TimeInterval? = nil, promote: Bool = true) {
        guard portals.contains(portal) else { return }
        var entry = health[portal] ?? PortalHealth()
        entry.degradedUntil = nil
        entry.lastFailedAt = nil
        if let rtt, rtt.isFinite, rtt >= 0 {
            entry.measuredRTT = rtt
        }
        health[portal] = entry
        if promote { preferredPortal = portal }
    }

    public func recordFailure(_ portal: URL) {
        guard portals.contains(portal) else { return }
        let now = uptime()
        var entry = health[portal] ?? PortalHealth()
        entry.degradedUntil = now + cooldownSeconds
        entry.lastFailedAt = now
        entry.measuredRTT = nil
        health[portal] = entry
        if preferredPortal == portal { preferredPortal = nil }
    }

    public func applyProbeResults(_ results: [ProbeResult]) -> URL? {
        for result in results {
            if result.failed {
                recordFailure(result.portal)
            } else {
                recordSuccess(result.portal, rtt: result.rtt, promote: false)
            }
        }
        let best = orderedPortals().first
        if let best, health[best]?.degradedUntil == nil {
            preferredPortal = best
        }
        return best
    }

    /// Failover transport / DNS / TLS / 5xx (sauf 501/509). Pas d’auth / rate-limit / 404.
    public static func shouldFailOver(after error: Error, httpStatus: Int? = nil) -> Bool {
        if error is CancellationError { return false }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return false }

        if let iptv = error as? IPTVError {
            switch iptv {
            case .httpStatus(let status):
                if [401, 403, 404, 405, 429, 451, 501, 509].contains(status) { return false }
                return status == 408 || (500...599).contains(status)
            case .incompleteCredentials, .invalidBaseURL, .decoding, .emptyPlaylist,
                 .playlistTooLarge, .playlistEntryLimit:
                return false
            case .circuitOpen:
                return true
            }
        }

        if let httpStatus {
            if [401, 403, 404, 405, 429, 451, 501, 509].contains(httpStatus) { return false }
            if httpStatus == 408 || (500...599).contains(httpStatus) { return true }
        }

        if nsError.domain == NSURLErrorDomain {
            return [
                NSURLErrorTimedOut,
                NSURLErrorCannotFindHost,
                NSURLErrorCannotConnectToHost,
                NSURLErrorNetworkConnectionLost,
                NSURLErrorDNSLookupFailed,
                NSURLErrorCannotLoadFromNetwork,
                NSURLErrorSecureConnectionFailed,
            ].contains(nsError.code)
        }
        return false
    }

    /// Réécrit `url` du portail source vers la cible (même chemin relatif).
    public static func rewriting(_ url: URL, from sourcePortal: URL, to targetPortal: URL) -> URL? {
        guard sameOrigin(sourcePortal, url),
              let urlParts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let sourceParts = URLComponents(url: sourcePortal, resolvingAgainstBaseURL: false),
              var targetParts = URLComponents(url: targetPortal, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var sourceBase = sourceParts.percentEncodedPath
        while sourceBase.hasSuffix("/") { sourceBase.removeLast() }
        let urlPath = urlParts.percentEncodedPath
        let suffix: String
        if sourceBase.isEmpty {
            suffix = urlPath
        } else if urlPath == sourceBase {
            suffix = ""
        } else if urlPath.hasPrefix(sourceBase + "/") {
            suffix = String(urlPath.dropFirst(sourceBase.count))
        } else {
            return nil
        }
        var targetBase = targetParts.percentEncodedPath
        while targetBase.hasSuffix("/") { targetBase.removeLast() }
        targetParts.percentEncodedPath = targetBase + suffix
        targetParts.percentEncodedQuery = urlParts.percentEncodedQuery
        targetParts.fragment = nil
        return targetParts.url
    }

    public static func sameOrigin(_ a: URL, _ b: URL) -> Bool {
        a.scheme?.lowercased() == b.scheme?.lowercased()
            && a.host?.lowercased() == b.host?.lowercased()
            && (a.port ?? defaultPort(a.scheme)) == (b.port ?? defaultPort(b.scheme))
    }

    private static func defaultPort(_ scheme: String?) -> Int? {
        switch scheme?.lowercased() {
        case "http": return 80
        case "https": return 443
        default: return nil
        }
    }
}
