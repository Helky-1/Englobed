import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Memory + optional disk cache for catalog JSON pages (Home / Discover).
/// Soft TTL serves fresh; past soft TTL still serves stale (SWR) while a refresh runs.
final class CatalogPageCache: @unchecked Sendable {
    static let shared = CatalogPageCache()
    private let lock = NSLock()
    private var memory: [String: (metas: [StremioMeta], at: Date)] = [:]
    /// Soft: treat as fresh. Hard: still usable as stale from memory/disk.
    private let softTTL: TimeInterval = 10 * 60
    private let hardTTL: TimeInterval = 24 * 60 * 60
    private let directory: URL?

    enum Hit {
        case fresh([StremioMeta])
        case stale([StremioMeta])
    }

    private struct DiskPayload: Codable {
        var metas: [StremioMeta]
        var at: Date
    }

    init(
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        if let root = cachesDirectory {
            let dir = root.appendingPathComponent("EnglobeD/catalogs", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            directory = dir
        } else {
            directory = nil
        }
    }

    func get(_ url: URL) -> Hit? {
        let key = url.absoluteString
        lock.lock()
        defer { lock.unlock() }
        if let hit = memory[key] {
            let age = Date().timeIntervalSince(hit.at)
            if age < softTTL { return .fresh(hit.metas) }
            if age < hardTTL { return .stale(hit.metas) }
        }
        if let disk = loadDiskLocked(key: key) {
            memory[key] = (disk.metas, disk.at)
            let age = Date().timeIntervalSince(disk.at)
            if age < softTTL { return .fresh(disk.metas) }
            if age < hardTTL { return .stale(disk.metas) }
        }
        return nil
    }

    func set(_ url: URL, metas: [StremioMeta]) {
        store(url, metas: metas, at: Date())
    }

    /// Horodatage choisi par l’appelant (tests SWR : frais / périmé / expiré).
    func store(_ url: URL, metas: [StremioMeta], at: Date) {
        let key = url.absoluteString
        lock.lock()
        memory[key] = (metas, at)
        saveDiskLocked(key: key, metas: metas, at: at)
        lock.unlock()
    }

    func clear() {
        lock.lock()
        memory.removeAll()
        if let directory {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        lock.unlock()
    }

    private func diskURL(for key: String) -> URL? {
        guard let directory else { return nil }
        let digest = key.data(using: .utf8).map { data -> String in
            var hash: UInt64 = 5381
            for byte in data { hash = ((hash << 5) &+ hash) &+ UInt64(byte) }
            return String(hash, radix: 16)
        } ?? "unknown"
        return directory.appendingPathComponent("\(digest).json")
    }

    private func loadDiskLocked(key: String) -> DiskPayload? {
        guard let url = diskURL(for: key),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(DiskPayload.self, from: data)
        else { return nil }
        return payload
    }

    private func saveDiskLocked(key: String, metas: [StremioMeta], at: Date) {
        guard let url = diskURL(for: key) else { return }
        let payload = DiskPayload(metas: metas, at: at)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
