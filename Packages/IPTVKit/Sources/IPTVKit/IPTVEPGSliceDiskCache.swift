import CryptoKit
import Foundation

/// Tranche EPG store (`epgByChannel` namespacé) pour now/next immédiat au cold start.
/// Bornée + TTL — pas le guide mondial. Empreinte multi-providers (ids + fingerprints credentials).
public struct IPTVEPGSliceDiskCache: Sendable {
    public let ttl: TimeInterval
    private let directory: URL
    private let fileName: String

    public struct Payload: Codable, Sendable {
        public var savedAt: Date
        public var fingerprint: String
        public var entries: [String: [IPTVEPGEntry]]

        public init(savedAt: Date, fingerprint: String, entries: [String: [IPTVEPGEntry]]) {
            self.savedAt = savedAt
            self.fingerprint = fingerprint
            self.entries = entries
        }
    }

    public init(
        ttl: TimeInterval = 30 * 60,
        fileName: String = "store-slice.json",
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        self.ttl = ttl
        self.fileName = fileName
        let root = (cachesDirectory ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("EnglobeD/iptv-epg", isDirectory: true)
        self.directory = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// Tests : répertoire isolé.
    public init(ttl: TimeInterval, fileName: String, directory: URL) {
        self.ttl = ttl
        self.fileName = fileName
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public func loadIfFresh(
        expectedFingerprint: String,
        now: Date = Date()
    ) -> [String: [IPTVEPGEntry]]? {
        guard let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            return nil
        }
        guard payload.fingerprint == expectedFingerprint else {
            clear()
            return nil
        }
        guard now.timeIntervalSince(payload.savedAt) < ttl else {
            clear()
            return nil
        }
        guard !payload.entries.isEmpty else { return nil }
        return payload.entries
    }

    public func save(
        _ entries: [String: [IPTVEPGEntry]],
        fingerprint: String,
        savedAt: Date = Date()
    ) {
        guard !entries.isEmpty, !fingerprint.isEmpty else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = Payload(savedAt: savedAt, fingerprint: fingerprint, entries: entries)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Empreinte stable des providers actifs (ordre trié) — sans mots de passe en clair.
    public static func fingerprint(providers: [(id: String, credentials: IPTVCredentials)]) -> String {
        let parts = providers
            .sorted { $0.id < $1.id }
            .map { "\($0.id):\($0.credentials.kind.rawValue):\(IPTVEPGDiskCache.fingerprint(for: $0.credentials))" }
        let material = parts.joined(separator: "|")
        let digest = SHA256.hash(data: Data(material.utf8))
        return digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private var fileURL: URL {
        directory.appendingPathComponent(fileName)
    }
}
