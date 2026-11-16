import Foundation

/// Auth QR + session (annexe A.2). Implementations store `authKey` in Keychain — never UserDefaults.
public protocol StremioAuthService: Sendable {
    func createLinkCode() async throws -> LinkCreateResult
    /// Poll until `authKey` or a hard error. Code 101 = still pending.
    func readLink(code: String) async throws -> String
    func getUser(authKey: String) async throws -> StremioUser
}

public protocol AddonRepository: Sendable {
    /// Refresh installed addons for the account; returns normalized, deduped entries with manifests.
    func refreshAddons(authKey: String) async throws -> [InstalledAddon]
    func cachedAddons() -> [InstalledAddon]
}

public struct InstalledAddon: Hashable, Sendable, Identifiable {
    public var transportURL: String
    public var baseURL: String
    public var manifest: AddonManifest

    public var id: String { manifest.id }

    public init(transportURL: String, baseURL: String, manifest: AddonManifest) {
        self.transportURL = transportURL
        self.baseURL = baseURL
        self.manifest = manifest
    }
}

public protocol CatalogService: Sendable {
    func homeRows(addons: [InstalledAddon]) async -> [CatalogRow]
    func search(query: String, addons: [InstalledAddon]) async -> [StremioMeta]
}

public struct CatalogRow: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var addonName: String
    public var metas: [StremioMeta]

    public init(id: String, title: String, addonName: String, metas: [StremioMeta]) {
        self.id = id
        self.title = title
        self.addonName = addonName
        self.metas = metas
    }
}

public protocol MetaService: Sendable {
    func meta(type: String, id: String, addons: [InstalledAddon]) async throws -> StremioMeta
    func clearCache()
}

public protocol StreamService: Sendable {
    /// Starts parallel fetches; yields options as they arrive (caller opens UI immediately).
    func streams(type: String, id: String, addons: [InstalledAddon]) -> AsyncStream<StreamOption>
}

public protocol SubtitleService: Sendable {
    func subtitles(type: String, id: String, addons: [InstalledAddon]) async -> [StremioSubtitle]
}

public protocol LibrarySyncService: Sendable {
    func pull(force: Bool) async throws -> [LibraryItem]
    func push(_ changes: [LibraryItem]) async throws
    func continueWatching() -> [LibraryItem]
    func recordProgress(item: LibraryItem, debounce: Bool) async
    func markWatched(_ item: LibraryItem) async
    func markUnwatched(_ item: LibraryItem) async
    func setInLibrary(_ item: LibraryItem, included: Bool) async
    func removeFromContinueWatching(_ item: LibraryItem) async
}
