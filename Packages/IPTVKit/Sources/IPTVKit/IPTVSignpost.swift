import Foundation
import os

/// Intervalles Instruments (`app.englobed.iptv` / `catalog`) :
/// `launch`, `catalog.load`, `catalog.apply`, `epg.firstProgramme`,
/// `indexed.replace`, `indexed.page`, `ui.window`.
public enum IPTVSignpost: Sendable {
    public static let subsystem = "app.englobed.iptv"
    public static let category = "catalog"

    private static let signposter = OSSignposter(subsystem: subsystem, category: category)

    public static func begin(_ name: StaticString) -> OSSignpostIntervalState {
        signposter.beginInterval(name, id: signposter.makeSignpostID())
    }

    public static func end(_ name: StaticString, _ state: OSSignpostIntervalState) {
        signposter.endInterval(name, state)
    }

    /// Hérite l’isolation de l’appelant (`#isolation`) pour rester utilisable
    /// depuis un `actor` sans envoyer une closure non-Sendable vers du `@concurrent`.
    public static func interval<T>(
        _ name: StaticString,
        isolation: isolated (any Actor)? = #isolation,
        _ body: () async throws -> T
    ) async rethrows -> T {
        let state = begin(name)
        defer { end(name, state) }
        return try await body()
    }

    public static func intervalSync<T>(
        _ name: StaticString,
        isolation: isolated (any Actor)? = #isolation,
        _ body: () throws -> T
    ) rethrows -> T {
        let state = begin(name)
        defer { end(name, state) }
        return try body()
    }
}
