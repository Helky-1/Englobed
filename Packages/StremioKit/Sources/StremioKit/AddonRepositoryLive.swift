import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Charge la collection d’addons du compte, normalise les URLs, dédoublonne, télécharge les manifests.
public final class LiveAddonRepository: AddonRepository, @unchecked Sendable {
    public static let manifestFetchConcurrency = 6
    public static let manifestTimeout: TimeInterval = 15

    private let client: StremioHTTPClient
    private let session: URLSession
    private let lock = NSLock()
    private var cache: [InstalledAddon] = []
    private let cacheRoot: URL?
    private var manifestDiskCache: URL?
    private var collectionFile: URL?

    public init(
        client: StremioHTTPClient = StremioHTTPClient(),
        session: URLSession = .shared,
        cacheDirectory: URL? = nil
    ) {
        self.client = client
        self.session = session
        let root: URL?
        if let cacheDirectory {
            root = cacheDirectory
        } else if let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            root = dir.appendingPathComponent("EnglobeD", isDirectory: true)
        } else {
            root = nil
        }
        self.cacheRoot = root
        if let root {
            let manifests = root.appendingPathComponent("manifests", isDirectory: true)
            try? FileManager.default.createDirectory(at: manifests, withIntermediateDirectories: true)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            manifestDiskCache = manifests
            collectionFile = root.appendingPathComponent("addon-collection.json")
        }
    }

    public func cachedAddons() -> [InstalledAddon] {
        lock.withLock { cache }
    }

    /// Restaure la dernière collection + manifests disque sans réseau. Remplit aussi le cache mémoire.
    public func hydrateCachedAddons() -> [InstalledAddon] {
        let pairs = loadPersistedCollection()
        guard !pairs.isEmpty else { return [] }
        let ordered = pairs.compactMap { cachedManifest(transport: $0.transport, base: $0.base) }
        lock.withLock { cache = ordered }
        return ordered
    }

    public func refreshAddons(authKey: String) async throws -> [InstalledAddon] {
        let collection: AddonCollectionResult = try await client.postEnvelope(
            AddonCollectionResult.self,
            path: "api/addonCollectionGet",
            body: ["type": "AddonCollectionGet", "authKey": authKey, "update": true]
        )

        let uniqueBases = Self.dedupeBases(collection.addons)
        persistCollection(uniqueBases)

        // SWR : servir le disque tout de suite, puis rafraîchir le réseau.
        let diskOrdered = uniqueBases.compactMap { cachedManifest(transport: $0.transport, base: $0.base) }
        if !diskOrdered.isEmpty {
            lock.withLock { cache = diskOrdered }
        }

        var installed: [InstalledAddon] = []
        installed.reserveCapacity(uniqueBases.count)
        await runLimited(uniqueBases, concurrency: Self.manifestFetchConcurrency) { pair in
            await self.loadManifest(transport: pair.transport, base: pair.base)
        } collect: { item in
            if let item { installed.append(item) }
        }

        let byBase = Dictionary(installed.map { ($0.baseURL.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = uniqueBases.compactMap { byBase[$0.base.lowercased()] }
        lock.withLock { cache = ordered }
        return ordered
    }

    // MARK: - Manifest network

    private func loadManifest(transport: String, base: String) async -> InstalledAddon? {
        guard let url = AddonURLBuilder.manifest(base: base) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = Self.manifestTimeout
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                return cachedManifest(transport: transport, base: base)
            }
            let manifest = try JSONDecoder().decode(AddonManifest.self, from: data)
            writeManifestCache(base: base, data: data)
            return InstalledAddon(transportURL: transport, baseURL: base, manifest: manifest)
        } catch {
            return cachedManifest(transport: transport, base: base)
        }
    }

    // MARK: - Disk

    private struct PersistedAddonEntry: Codable {
        var transport: String
        var base: String
    }

    private func loadPersistedCollection() -> [(transport: String, base: String)] {
        guard let file = collectionFile,
              let data = try? Data(contentsOf: file),
              let entries = try? JSONDecoder().decode([PersistedAddonEntry].self, from: data)
        else { return [] }
        return entries.map { ($0.transport, $0.base) }
    }

    private func persistCollection(_ pairs: [(transport: String, base: String)]) {
        guard let file = collectionFile else { return }
        let entries = pairs.map { PersistedAddonEntry(transport: $0.transport, base: $0.base) }
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: file, options: .atomic)
    }

    private func cacheFile(for base: String) -> URL? {
        guard let dir = manifestDiskCache else { return nil }
        let name = Data(base.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return dir.appendingPathComponent(name + ".json")
    }

    private func writeManifestCache(base: String, data: Data) {
        guard let file = cacheFile(for: base) else { return }
        try? data.write(to: file, options: .atomic)
    }

    private func cachedManifest(transport: String, base: String) -> InstalledAddon? {
        guard let file = cacheFile(for: base),
              let data = try? Data(contentsOf: file),
              let manifest = try? JSONDecoder().decode(AddonManifest.self, from: data)
        else { return nil }
        return InstalledAddon(transportURL: transport, baseURL: base, manifest: manifest)
    }

    // MARK: - Helpers

    static func dedupeBases(_ entries: [AddonCollectionEntry]) -> [(transport: String, base: String)] {
        var seen = Set<String>()
        var uniqueBases: [(transport: String, base: String)] = []
        for entry in entries {
            let base = entry.baseURL
            let key = base.lowercased()
            guard !base.isEmpty, seen.insert(key).inserted else { continue }
            uniqueBases.append((entry.transportUrl, base))
        }
        return uniqueBases
    }

    /// File de concurrence bornée (sliding window) pour TaskGroup.
    private func runLimited<Job: Sendable, Output: Sendable>(
        _ jobs: [Job],
        concurrency: Int,
        work: @escaping @Sendable (Job) async -> Output,
        collect: (Output) -> Void
    ) async {
        let limit = max(1, concurrency)
        await withTaskGroup(of: Output.self) { group in
            var next = 0
            var running = 0
            while running < limit, next < jobs.count {
                let job = jobs[next]
                next += 1
                running += 1
                group.addTask { await work(job) }
            }
            while running > 0 {
                let output = await group.next()!
                running -= 1
                collect(output)
                if next < jobs.count {
                    let job = jobs[next]
                    next += 1
                    running += 1
                    group.addTask { await work(job) }
                }
            }
        }
    }
}
