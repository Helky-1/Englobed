import CryptoKit
import Foundation

/// Cache disque XMLTV brut (TTL) — évite de re-télécharger au cold start / après kill.
/// Empreinte sans mot de passe en clair (hash kind + hôtes / user / playlist / epgURL).
public struct IPTVEPGDiskCache: Sendable {
    public let fingerprint: String
    public let ttl: TimeInterval
    private let directory: URL

    private struct Meta: Codable, Sendable {
        var fetchedAt: Date
        var byteCount: Int
    }

    public init(
        credentials: IPTVCredentials,
        ttl: TimeInterval = 30 * 60,
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        self.fingerprint = Self.fingerprint(for: credentials)
        self.ttl = ttl
        let root = (cachesDirectory ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("EnglobeD/iptv-epg", isDirectory: true)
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

    public func loadIfFresh(now: Date = Date()) -> (data: Data, fetchedAt: Date)? {
        let metaURL = metaFileURL
        let dataURL = dataFileURL
        guard let metaData = try? Data(contentsOf: metaURL),
              let meta = try? JSONDecoder().decode(Meta.self, from: metaData) else {
            return nil
        }
        guard now.timeIntervalSince(meta.fetchedAt) < ttl else {
            clear()
            return nil
        }
        guard let data = try? Data(contentsOf: dataURL), !data.isEmpty else {
            clear()
            return nil
        }
        return (data, meta.fetchedAt)
    }

    public func save(_ data: Data, fetchedAt: Date = Date()) {
        guard !data.isEmpty else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: dataFileURL, options: .atomic)
        let meta = Meta(fetchedAt: fetchedAt, byteCount: data.count)
        if let encoded = try? JSONEncoder().encode(meta) {
            try? encoded.write(to: metaFileURL, options: .atomic)
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: dataFileURL)
        try? FileManager.default.removeItem(at: metaFileURL)
    }

    public static func fingerprint(for credentials: IPTVCredentials) -> String {
        var parts: [String] = [credentials.kind.rawValue]
        switch credentials.kind {
        case .xtream:
            parts.append(credentials.baseURL ?? "")
            parts.append(credentials.username ?? "")
        case .m3u:
            parts.append(credentials.playlistURL ?? "")
            parts.append(credentials.epgURL ?? "")
        }
        let material = parts.joined(separator: "\n")
        let digest = SHA256.hash(data: Data(material.utf8))
        return digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private var dataFileURL: URL {
        directory.appendingPathComponent("\(fingerprint).xmltv")
    }

    private var metaFileURL: URL {
        directory.appendingPathComponent("\(fingerprint).meta.json")
    }
}
