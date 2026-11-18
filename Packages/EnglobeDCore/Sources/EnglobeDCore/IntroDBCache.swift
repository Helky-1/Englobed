import Foundation

/// Cache mémoire (NSCache) + disque borné (~2 Mo, purge LRU). TTL injectable via `now`.
public final class IntroDBCache: @unchecked Sendable {
    public static let positiveTTL: TimeInterval = 7 * 24 * 60 * 60
    public static let negativeTTL: TimeInterval = 24 * 60 * 60
    public static let maxDiskBytes: Int = 2 * 1024 * 1024

    private let memory = NSCache<NSString, Box>()
    private let directory: URL
    private let lock = NSLock()
    private let maxDiskBytes: Int
    private var clock: @Sendable () -> Date

    private final class Box: NSObject {
        let record: IntroDBCacheRecord
        init(_ record: IntroDBCacheRecord) { self.record = record }
    }

    private struct IndexEntry: Codable {
        var key: String
        var fileName: String
        var size: Int
        var fetchedAt: Date
        var lastAccess: Date
    }

    private struct IndexFile: Codable {
        var entries: [IndexEntry]
    }

    public init(
        directory: URL? = nil,
        maxDiskBytes: Int = IntroDBCache.maxDiskBytes,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        let root = directory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("EnglobeD/introdb", isDirectory: true)
        self.directory = root
        self.maxDiskBytes = maxDiskBytes
        self.clock = clock
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        memory.countLimit = 64
    }

    public func setClock(_ clock: @escaping @Sendable () -> Date) {
        lock.lock()
        self.clock = clock
        lock.unlock()
    }

    public func get(_ key: String, now: Date? = nil) -> (segments: [IntroDBSegment], source: IntroDBFetchSource)? {
        let now = now ?? currentDate()
        if let box = memory.object(forKey: key as NSString) {
            if isFresh(box.record, now: now) {
                touchDisk(key, now: now)
                return (box.record.segments, .memoryCache)
            }
            memory.removeObject(forKey: key as NSString)
        }
        guard let record = loadDisk(key) else { return nil }
        if isFresh(record, now: now) {
            memory.setObject(Box(record), forKey: key as NSString)
            touchDisk(key, now: now)
            return (record.segments, .diskCache)
        }
        remove(key)
        return nil
    }

    public func put(_ key: String, segments: [IntroDBSegment], isEmpty: Bool, now: Date? = nil) {
        let now = now ?? currentDate()
        let record = IntroDBCacheRecord(fetchedAt: now, segments: segments, isEmpty: isEmpty)
        memory.setObject(Box(record), forKey: key as NSString)
        saveDisk(key, record: record, now: now)
    }

    public func remove(_ key: String) {
        memory.removeObject(forKey: key as NSString)
        lock.lock()
        defer { lock.unlock() }
        var index = loadIndex()
        if let entry = index.entries.first(where: { $0.key == key }) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(entry.fileName))
            index.entries.removeAll { $0.key == key }
            saveIndex(index)
        }
    }

    public func clear() {
        memory.removeAllObjects()
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        saveIndex(IndexFile(entries: []))
    }

    // MARK: - Private

    private func currentDate() -> Date {
        lock.lock()
        let date = clock()
        lock.unlock()
        return date
    }

    private func isFresh(_ record: IntroDBCacheRecord, now: Date) -> Bool {
        let ttl = record.isEmpty ? Self.negativeTTL : Self.positiveTTL
        return now.timeIntervalSince(record.fetchedAt) < ttl
    }

    private func fileName(for key: String) -> String {
        let digest = Data(key.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return digest + ".json"
    }

    private func loadDisk(_ key: String) -> IntroDBCacheRecord? {
        lock.lock()
        defer { lock.unlock() }
        let name = fileName(for: key)
        let url = directory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(IntroDBCacheRecord.self, from: data)
        else { return nil }
        return record
    }

    private func saveDisk(_ key: String, record: IntroDBCacheRecord, now: Date) {
        lock.lock()
        defer { lock.unlock() }
        let name = fileName(for: key)
        let url = directory.appendingPathComponent(name)
        guard let data = try? JSONEncoder().encode(record) else { return }
        try? data.write(to: url, options: .atomic)
        var index = loadIndex()
        index.entries.removeAll { $0.key == key }
        index.entries.append(IndexEntry(key: key, fileName: name, size: data.count, fetchedAt: record.fetchedAt, lastAccess: now))
        purgeLRU(&index)
        saveIndex(index)
    }

    private func touchDisk(_ key: String, now: Date) {
        lock.lock()
        defer { lock.unlock() }
        var index = loadIndex()
        if let i = index.entries.firstIndex(where: { $0.key == key }) {
            index.entries[i].lastAccess = now
            saveIndex(index)
        }
    }

    private func purgeLRU(_ index: inout IndexFile) {
        var total = index.entries.reduce(0) { $0 + $1.size }
        guard total > maxDiskBytes else { return }
        index.entries.sort { $0.lastAccess < $1.lastAccess }
        while total > maxDiskBytes, let oldest = index.entries.first {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(oldest.fileName))
            total -= oldest.size
            index.entries.removeFirst()
            memory.removeObject(forKey: oldest.key as NSString)
        }
    }

    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    private func loadIndex() -> IndexFile {
        guard let data = try? Data(contentsOf: indexURL),
              let index = try? JSONDecoder().decode(IndexFile.self, from: data)
        else { return IndexFile(entries: []) }
        return index
    }

    private func saveIndex(_ index: IndexFile) {
        guard let data = try? JSONEncoder().encode(index) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
