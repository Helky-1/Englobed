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
    /// Retire un addon du compte Stremio (`addonCollectionSet`), puis met à jour le cache local.
    func uninstallAddon(id: String, authKey: String) async throws -> [InstalledAddon]
    func cachedAddons() -> [InstalledAddon]
    /// Restaure la dernière collection + manifests disque sans réseau (peut être vide).
    func hydrateCachedAddons() -> [InstalledAddon]
}

public extension AddonRepository {
    func hydrateCachedAddons() -> [InstalledAddon] { [] }
}

public struct InstalledAddon: Hashable, Sendable, Identifiable {
    public var transportURL: String
    public var baseURL: String
    public var manifest: AddonManifest
    public var flags: AddonDescriptorFlags

    public var id: String { manifest.id }
    public var isProtected: Bool { flags.protected }

    public init(
        transportURL: String,
        baseURL: String,
        manifest: AddonManifest,
        flags: AddonDescriptorFlags = AddonDescriptorFlags()
    ) {
        self.transportURL = transportURL
        self.baseURL = baseURL
        self.manifest = manifest
        self.flags = flags
    }
}

public protocol CatalogService: Sendable {
    func homeRows(addons: [InstalledAddon]) async -> [CatalogRow]
    /// Charge les catalogues Home en parallèle ; yield dès qu’une rangée est prête (ordre = index stable addon/catalogue).
    /// Les émissions `unavailable` (metas vides) signalent un slot terminé sans contenu.
    func homeRowsStream(addons: [InstalledAddon]) -> AsyncStream<HomeCatalogEmission>
    func search(query: String, addons: [InstalledAddon]) async -> [StremioMeta]
    /// Page suivante d’un catalogue (`skip` = nombre déjà chargés).
    func catalogPage(
        baseURL: String,
        type: String,
        catalogID: String,
        skip: Int,
        extras: [String: String]
    ) async -> [StremioMeta]
}

public extension CatalogService {
    func catalogPage(baseURL: String, type: String, catalogID: String, skip: Int) async -> [StremioMeta] {
        await catalogPage(baseURL: baseURL, type: type, catalogID: catalogID, skip: skip, extras: [:])
    }
}

public struct CatalogRow: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var addonName: String
    public var baseURL: String
    public var catalogType: String
    public var catalogID: String
    public var metas: [StremioMeta]

    public init(
        id: String,
        title: String,
        addonName: String,
        baseURL: String,
        catalogType: String,
        catalogID: String,
        metas: [StremioMeta]
    ) {
        self.id = id
        self.title = title
        self.addonName = addonName
        self.baseURL = baseURL
        self.catalogType = catalogType
        self.catalogID = catalogID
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
