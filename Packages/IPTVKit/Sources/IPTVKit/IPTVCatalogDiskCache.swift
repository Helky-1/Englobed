import Foundation

/// Snapshot disque du catalogue canaux (sans EPG) — first paint Live TV / Home IPTV.
/// Empreinte = même fingerprint que l’EPG (`IPTVEPGDiskCache`) pour invalider avec les credentials.
public struct IPTVCatalogDiskCache: Sendable {
    public let fingerprint: String
    public let ttl: TimeInterval
    private let directory: URL

    private struct Meta: Codable, Sendable {
        var fetchedAt: Date
        var channelCount: Int
    }

    private struct Payload: Codable, Sendable {
        var categories: [IPTVCategory]
        var channels: [IPTVChannel]
        var channelIdsByCategory: [String: [String]]
        var kind: IPTVSourceKind
        var maxConnections: Int
        var providerId: String
        var accountStatus: IPTVAccountStatus?
    }

    public init(
        credentials: IPTVCredentials,
        ttl: TimeInterval = 7 * 24 * 60 * 60,
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        self.fingerprint = IPTVEPGDiskCache.fingerprint(for: credentials)
        self.ttl = ttl
        let root = (cachesDirectory ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("EnglobeD/iptv-catalog", isDirectory: true)
        self.directory = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// Pour tests (répertoire isolé).
    public init(fingerprint: String, ttl: TimeInterval, directory: URL) {
        self.fingerprint = fingerprint
        self.ttl = ttl
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public func loadIfFresh(now: Date = Date()) -> IPTVCatalogSnapshot? {
        guard let metaData = try? Data(contentsOf: metaFileURL),
              let meta = try? JSONDecoder().decode(Meta.self, from: metaData) else {
            return nil
        }
        guard now.timeIntervalSince(meta.fetchedAt) < ttl else {
            clear()
            return nil
        }
        guard let data = try? Data(contentsOf: dataFileURL),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              !payload.channels.isEmpty else {
            clear()
            return nil
        }
        return IPTVCatalogSnapshot(
            categories: payload.categories,
            channels: payload.channels,
            channelIdsByCategory: payload.channelIdsByCategory,
            epgByChannel: [:],
            kind: payload.kind,
            maxConnections: payload.maxConnections,
            providerId: payload.providerId,
            accountStatus: payload.accountStatus
        )
    }

    public func save(_ snapshot: IPTVCatalogSnapshot, fetchedAt: Date = Date()) {
        guard !snapshot.channels.isEmpty else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = Payload(
            categories: snapshot.categories,
            channels: snapshot.channels,
            channelIdsByCategory: snapshot.channelIdsByCategory,
            kind: snapshot.kind,
            maxConnections: snapshot.maxConnections,
            providerId: snapshot.providerId,
            accountStatus: snapshot.accountStatus
        )
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: dataFileURL, options: .atomic)
        let meta = Meta(fetchedAt: fetchedAt, channelCount: snapshot.channels.count)
        if let encoded = try? JSONEncoder().encode(meta) {
            try? encoded.write(to: metaFileURL, options: .atomic)
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: dataFileURL)
        try? FileManager.default.removeItem(at: metaFileURL)
    }

    private var dataFileURL: URL {
        directory.appendingPathComponent("\(fingerprint).catalog.json")
    }

    private var metaFileURL: URL {
        directory.appendingPathComponent("\(fingerprint).catalog.meta.json")
    }
}
