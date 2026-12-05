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

    /// Fichier XMLTV brut (le contenu n’est pas chargé).
    public var xmltvFileURL: URL { dataFileURL }

    /// Meta + taille fichier seulement — ne lit pas le XMLTV.
    public func loadIfFresh(now: Date = Date()) -> (fileURL: URL, fetchedAt: Date)? {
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
        guard FileManager.default.fileExists(atPath: dataURL.path) else {
            clear()
            return nil
        }
        let size = Self.fileSize(dataURL) ?? meta.byteCount
        guard size > 0 else {
            clear()
            return nil
        }
        return (dataURL, meta.fetchedAt)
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

    /// Après un téléchargement déjà déplacé vers `xmltvFileURL`.
    @discardableResult
    public func noteStoredFile(fetchedAt: Date = Date()) -> Bool {
        let url = dataFileURL
        guard let size = Self.fileSize(url), size > 0 else { return false }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let meta = Meta(fetchedAt: fetchedAt, byteCount: size)
        guard let encoded = try? JSONEncoder().encode(meta) else { return false }
        do {
            try encoded.write(to: metaFileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Déplace un fichier temporaire URLSession vers `destination` (même volume, sinon copie).
    public static func moveReplacement(from tempURL: URL, to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        do {
            try fm.moveItem(at: tempURL, to: destination)
        } catch {
            try fm.copyItem(at: tempURL, to: destination)
            try? fm.removeItem(at: tempURL)
        }
    }

    private static func fileSize(_ url: URL) -> Int? {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize { return size }
        guard let raw = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] else { return nil }
        if let number = raw as? NSNumber { return number.intValue }
        if let int = raw as? Int { return int }
        return nil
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
