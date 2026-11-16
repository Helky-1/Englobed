import Foundation

/// Charge la collection d’addons du compte, normalise les URLs, dédoublonne, télécharge les manifests.
public final class LiveAddonRepository: AddonRepository, @unchecked Sendable {
    private let client: StremioHTTPClient
    private let session: URLSession
    private let lock = NSLock()
    private var cache: [InstalledAddon] = []
    private var manifestDiskCache: URL?

    public init(client: StremioHTTPClient = StremioHTTPClient(), session: URLSession = .shared) {
        self.client = client
        self.session = session
        if let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let folder = dir.appendingPathComponent("EnglobeD/manifests", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            manifestDiskCache = folder
        }
    }

    public func cachedAddons() -> [InstalledAddon] {
        lock.lock()
        defer { lock.unlock() }
        return cache
    }

    public func refreshAddons(authKey: String) async throws -> [InstalledAddon] {
        let collection: AddonCollectionResult = try await client.postEnvelope(
            AddonCollectionResult.self,
            path: "api/addonCollectionGet",
            body: ["type": "AddonCollectionGet", "authKey": authKey, "update": true]
        )

        var seen = Set<String>()
        var uniqueBases: [(transport: String, base: String)] = []
        for entry in collection.addons {
            let base = entry.baseURL
            let key = base.lowercased()
            guard !base.isEmpty, seen.insert(key).inserted else { continue }
            uniqueBases.append((entry.transportUrl, base))
        }

        var installed: [InstalledAddon] = []
        await withTaskGroup(of: InstalledAddon?.self) { group in
            for pair in uniqueBases {
                group.addTask { [self] in
                    await self.loadManifest(transport: pair.transport, base: pair.base)
                }
            }
            for await item in group {
                if let item { installed.append(item) }
            }
        }

        let byBase = Dictionary(uniqueKeysWithValues: installed.map { ($0.baseURL.lowercased(), $0) })
        let ordered = uniqueBases.compactMap { byBase[$0.base.lowercased()] }
        lock.lock()
        cache = ordered
        lock.unlock()
        return ordered
    }

    private func loadManifest(transport: String, base: String) async -> InstalledAddon? {
        guard let url = AddonURLBuilder.manifest(base: base) else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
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
}
