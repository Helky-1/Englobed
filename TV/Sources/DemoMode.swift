import SwiftUI

/// Ancien mode capture d’écran (serveur Jellyfin démo). Neutralisé : EnglobeD est Stremio-only.
enum DemoMode {
    static var server: String? { nil }
    static var screen: String { "home" }
    static var itemId: String? { nil }
    static var user: String { "Alex" }

    static var active: Bool { false }
    static var keepsRailShut: Bool { false }
    static var holdsControls: Bool { false }

    @MainActor
    static func start(_ session: Session) async {}

    @MainActor
    static func item(_ session: Session) async -> Item? { nil }
}
