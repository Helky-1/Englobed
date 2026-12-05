import Foundation

/// Snapshot disque du catalogue canaux (sans EPG) — first paint Live TV / Home IPTV.
/// Empreinte credentials = même fingerprint que l’EPG (`IPTVEPGDiskCache`).
/// TTL défaut **6 h** (SWR) ; `channelIdsByCategory` recalculé au chargement (pas persisté).
public struct IPTVCatalogDiskCache: Sendable {
    public let fingerprint: String
    public let ttl: TimeInterval
    private let directory: URL

    /// Codec disque retenu après mesure JSON vs PropertyList binaire (voir tests).
    public enum Codec: String, Sendable {
        case propertyListBinary
        case json
    }

    public static let preferredCodec: Codec = .propertyListBinary
    public static let defaultTTL: TimeInterval = 6 * 60 * 60

    private struct Meta: Codable, Sendable {
        var fetchedAt: Date
        var channelCount: Int
        var codec: String?
    }

    /// Payload courant — sans `channelIdsByCategory` (recalculable).
    private struct Payload: Codable, Sendable {
        var categories: [IPTVCategory]
        var channels: [IPTVChannel]
        var kind: IPTVSourceKind
        var maxConnections: Int
        var providerId: String
        var accountStatus: IPTVAccountStatus?
    }

    /// Ancien JSON (peut contenir `channelIdsByCategory`) — migration douce.
    private struct LegacyPayload: Codable, Sendable {
        var categories: [IPTVCategory]
        var channels: [IPTVChannel]
        var channelIdsByCategory: [String: [String]]?
        var kind: IPTVSourceKind
        var maxConnections: Int
        var providerId: String
        var accountStatus: IPTVAccountStatus?
    }

    public init(
        credentials: IPTVCredentials,
        ttl: TimeInterval = IPTVCatalogDiskCache.defaultTTL,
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

    /// Frais selon TTL — **ne supprime pas** le fichier s’il est périmé (SWR).
    public func loadIfFresh(now: Date = Date()) -> IPTVCatalogSnapshot? {
        guard let decoded = decodeStored() else { return nil }
        guard now.timeIntervalSince(decoded.fetchedAt) < ttl else { return nil }
        return decoded.snapshot
    }

    /// Snapshot disque même périmé (SWR / repli réseau). `nil` si absent ou illisible.
    public func loadStaleOrAny(now: Date = Date()) -> IPTVCatalogSnapshot? {
        decodeStored()?.snapshot
    }

    /// `true` si un fichier existe et est encore dans le TTL.
    public func isFresh(now: Date = Date()) -> Bool {
        guard let decoded = decodeStored() else { return false }
        return now.timeIntervalSince(decoded.fetchedAt) < ttl
    }

    public func save(_ snapshot: IPTVCatalogSnapshot, fetchedAt: Date = Date()) {
        guard !snapshot.channels.isEmpty else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = Payload(
            categories: snapshot.categories,
            channels: snapshot.channels,
            kind: snapshot.kind,
            maxConnections: snapshot.maxConnections,
            providerId: snapshot.providerId,
            accountStatus: snapshot.accountStatus
        )
        guard let data = Self.encode(payload, codec: Self.preferredCodec) else { return }
        try? data.write(to: dataFileURL(for: Self.preferredCodec), options: .atomic)
        // Retire l’ancien JSON s’il reste.
        try? FileManager.default.removeItem(at: legacyJSONFileURL)
        let meta = Meta(
            fetchedAt: fetchedAt,
            channelCount: snapshot.channels.count,
            codec: Self.preferredCodec.rawValue
        )
        if let encoded = try? JSONEncoder().encode(meta) {
            try? encoded.write(to: metaFileURL, options: .atomic)
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: dataFileURL(for: .propertyListBinary))
        try? FileManager.default.removeItem(at: legacyJSONFileURL)
        try? FileManager.default.removeItem(at: metaFileURL)
    }

    // MARK: - Encode / decode (mesure + migration)

    public static func encode(_ snapshot: IPTVCatalogSnapshot, codec: Codec) -> Data? {
        let payload = Payload(
            categories: snapshot.categories,
            channels: snapshot.channels,
            kind: snapshot.kind,
            maxConnections: snapshot.maxConnections,
            providerId: snapshot.providerId,
            accountStatus: snapshot.accountStatus
        )
        return encode(payload, codec: codec)
    }

    public static func decodeSnapshot(from data: Data, codec: Codec) -> IPTVCatalogSnapshot? {
        switch codec {
        case .propertyListBinary:
            let decoder = PropertyListDecoder()
            if let payload = try? decoder.decode(Payload.self, from: data) {
                return snapshot(from: payload)
            }
            // Migration : ancien JSON écrit sous extension plist / données mixtes.
            return decodeLegacyJSON(data)
        case .json:
            if let payload = try? JSONDecoder().decode(Payload.self, from: data) {
                return snapshot(from: payload)
            }
            return decodeLegacyJSON(data)
        }
    }

    private static func encode(_ payload: Payload, codec: Codec) -> Data? {
        switch codec {
        case .propertyListBinary:
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            return try? encoder.encode(payload)
        case .json:
            return try? JSONEncoder().encode(payload)
        }
    }

    private static func snapshot(from payload: Payload) -> IPTVCatalogSnapshot {
        IPTVCatalogSnapshot(
            categories: payload.categories,
            channels: payload.channels,
            channelIdsByCategory: nil,
            epgByChannel: [:],
            kind: payload.kind,
            maxConnections: payload.maxConnections,
            providerId: payload.providerId,
            accountStatus: payload.accountStatus
        )
    }

    private static func decodeLegacyJSON(_ data: Data) -> IPTVCatalogSnapshot? {
        guard let legacy = try? JSONDecoder().decode(LegacyPayload.self, from: data),
              !legacy.channels.isEmpty else {
            return nil
        }
        return IPTVCatalogSnapshot(
            categories: legacy.categories,
            channels: legacy.channels,
            channelIdsByCategory: legacy.channelIdsByCategory,
            epgByChannel: [:],
            kind: legacy.kind,
            maxConnections: legacy.maxConnections,
            providerId: legacy.providerId,
            accountStatus: legacy.accountStatus
        )
    }

    private func decodeStored() -> (snapshot: IPTVCatalogSnapshot, fetchedAt: Date)? {
        let metaFetchedAt: Date = {
            guard let metaData = try? Data(contentsOf: metaFileURL),
                  let meta = try? JSONDecoder().decode(Meta.self, from: metaData) else {
                return Date.distantPast
            }
            return meta.fetchedAt
        }()

        // Codec préféré (plist), puis legacy JSON — fichier illisible → nil, pas de crash.
        if let data = try? Data(contentsOf: dataFileURL(for: .propertyListBinary)),
           let snapshot = Self.decodeSnapshot(from: data, codec: .propertyListBinary) {
            // Meta absente → distantPast → traité comme périmé (SWR), pas comme frais.
            return (snapshot, metaFetchedAt)
        }
        if let data = try? Data(contentsOf: legacyJSONFileURL),
           let snapshot = Self.decodeSnapshot(from: data, codec: .json) {
            return (snapshot, metaFetchedAt)
        }
        return nil
    }

    private func dataFileURL(for codec: Codec) -> URL {
        switch codec {
        case .propertyListBinary:
            return directory.appendingPathComponent("\(fingerprint).catalog.plist")
        case .json:
            return legacyJSONFileURL
        }
    }

    private var legacyJSONFileURL: URL {
        directory.appendingPathComponent("\(fingerprint).catalog.json")
    }

    private var metaFileURL: URL {
        directory.appendingPathComponent("\(fingerprint).catalog.meta.json")
    }
}
