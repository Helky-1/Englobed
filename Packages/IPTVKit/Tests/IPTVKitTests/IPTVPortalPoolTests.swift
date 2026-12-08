import Foundation
import Testing
@testable import IPTVKit

@Suite("IPTVPortalPool")
struct IPTVPortalPoolTests {
    @Test("Failover refusé sur 401 / 429")
    func noFailoverOnAuthOrRateLimit() {
        #expect(!IPTVPortalPool.shouldFailOver(after: IPTVError.httpStatus(401)))
        #expect(!IPTVPortalPool.shouldFailOver(after: IPTVError.httpStatus(429)))
        #expect(!IPTVPortalPool.shouldFailOver(after: IPTVError.decoding))
    }

    @Test("Failover sur timeout DNS et 503")
    func failoverOnTransport() {
        #expect(IPTVPortalPool.shouldFailOver(after: IPTVError.httpStatus(503)))
        let dns = NSError(domain: NSURLErrorDomain, code: NSURLErrorDNSLookupFailed)
        #expect(IPTVPortalPool.shouldFailOver(after: dns))
    }

    @Test("resolvedPortalURLs déduplique primaire + secours")
    func resolvedPortals() {
        let creds = IPTVCredentials(
            kind: .xtream,
            baseURL: "http://a.example:8080",
            username: "u",
            password: "p",
            alternateBaseURLs: [
                "http://a.example:8080",
                "http://b.example:8080",
                "http://b.example:8080/",
            ]
        )
        let portals = creds.resolvedPortalURLs()
        #expect(portals.count == 2)
        #expect(portals[0].host == "a.example")
        #expect(portals[1].host == "b.example")
    }

    @Test("Échec puis ordre : dégradé en dernier")
    func orderedAfterFailure() async {
        let a = URL(string: "http://a.example")!
        let b = URL(string: "http://b.example")!
        let pool = IPTVPortalPool(portals: [a, b], uptime: { 100 })
        await pool.recordFailure(a)
        let ordered = await pool.orderedPortals()
        #expect(ordered.first == b)
        #expect(ordered.last == a)
    }
}
