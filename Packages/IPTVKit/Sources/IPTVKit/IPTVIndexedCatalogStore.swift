import Foundation

/// Erreurs du catalogue SQLite indexé (pages chaînes).
public enum IPTVIndexedCatalogError: Error, Equatable, Sendable {
    case unavailable
    case tooLarge
    case invalidRecord
}

/// Métadonnées persistées avec un replace catalogue.
public struct IPTVIndexedCatalogMeta: Equatable, Sendable {
    public var fetchedAt: Date
    public var channelCount: Int
    public var kind: IPTVSourceKind
    public var maxConnections: Int
    public var providerId: String
    public var contentFingerprint: IPTVCatalogContentFingerprint
    public var accountStatus: IPTVAccountStatus?

    public init(
        fetchedAt: Date,
        channelCount: Int,
        kind: IPTVSourceKind,
        maxConnections: Int,
        providerId: String,
        contentFingerprint: IPTVCatalogContentFingerprint,
        accountStatus: IPTVAccountStatus? = nil
    ) {
        self.fetchedAt = fetchedAt
        self.channelCount = channelCount
        self.kind = kind
        self.maxConnections = maxConnections
        self.providerId = providerId
        self.contentFingerprint = contentFingerprint
        self.accountStatus = accountStatus
    }
}

/// Catalogue chaînes en SQLite (pages SQL) — hors campagne.
///
/// Adapté de l’idée Plozz `LiveTVIndexedCache` **sans** chiffrement, identity sync,
/// ni programmes EPG ici. Écrit en parallèle du plist SWR via `IPTVCatalogService`
/// (`persist` / `ensureIndexed`). La fenêtre UI Live TV lit les pages via
/// `indexedChannelIds` (repli mémoire si multi-provider / index absent).
///
/// Fenêtre max lecture : `maximumPageChannels` (200). Écriture plafonnée à
/// `maximumEntries` (aligné limites M3U).
public actor IPTVIndexedCatalogStore {
    public static let maximumPageChannels = 200
    public static let maximumEntries = 100_000
    public static let defaultTTL: TimeInterval = IPTVCatalogDiskCache.defaultTTL

    private let fingerprint: String
    private let url: URL
    /// Plafond d’écriture (surchargeable en tests).
    private let entryLimit: Int
    private var connection: IPTVSQLiteConnection?
    private let encoder: PropertyListEncoder = {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return encoder
    }()
    private let decoder = PropertyListDecoder()
    private let jsonEncoder = JSONEncoder()
    private let jsonDecoder = JSONDecoder()

    public init(
        fingerprint: String,
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
        maximumEntries: Int = IPTVIndexedCatalogStore.maximumEntries
    ) {
        self.fingerprint = fingerprint
        self.entryLimit = max(1, maximumEntries)
        let root = (cachesDirectory ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("EnglobeD/iptv-indexed", isDirectory: true)
        self.url = root.appendingPathComponent("\(fingerprint).catalog.sqlite")
    }

    /// Init tests (répertoire isolé).
    public init(
        fingerprint: String,
        directory: URL,
        maximumEntries: Int = IPTVIndexedCatalogStore.maximumEntries
    ) {
        self.fingerprint = fingerprint
        self.entryLimit = max(1, maximumEntries)
        self.url = directory.appendingPathComponent("\(fingerprint).catalog.sqlite")
    }

    public init(
        credentials: IPTVCredentials,
        cachesDirectory: URL? = nil,
        maximumEntries: Int = IPTVIndexedCatalogStore.maximumEntries
    ) {
        self.init(
            fingerprint: IPTVEPGDiskCache.fingerprint(for: credentials),
            cachesDirectory: cachesDirectory,
            maximumEntries: maximumEntries
        )
    }

    // MARK: - Lifecycle

    public func close() {
        connection?.close()
        connection = nil
    }

    public func clear() throws {
        let db = try database()
        try db.transaction {
            try db.execute("DELETE FROM channels")
            try db.execute("DELETE FROM categories")
            try db.execute("DELETE FROM meta")
        }
    }

    /// Remplace entièrement le catalogue (transaction). Refuse si > `maximumEntries`.
    public func replace(_ snapshot: IPTVCatalogSnapshot, fetchedAt: Date = .now) throws {
        guard !snapshot.channels.isEmpty else { return }
        guard snapshot.channels.count <= entryLimit else {
            throw IPTVIndexedCatalogError.tooLarge
        }

        try IPTVSignpost.intervalSync("indexed.replace") {
            do {
                let db = try database()
                let fingerprint = IPTVCatalogContentFingerprint.make(snapshot: snapshot)
                var categoryOrdinals: [String: Int] = [:]
                categoryOrdinals.reserveCapacity(64)

                try db.transaction {
                    try db.execute("DELETE FROM channels")
                    try db.execute("DELETE FROM categories")
                    try db.execute("DELETE FROM meta")

                    for (ordinal, category) in snapshot.categories.enumerated() {
                        try db.execute(
                            "INSERT INTO categories(id, ordinal, name) VALUES(?,?,?)",
                            [.text(category.id), .integer(Int64(ordinal)), .text(category.name)]
                        )
                    }

                    for (ordinal, channel) in snapshot.channels.enumerated() {
                        if ordinal.isMultiple(of: 256) {
                            try Task.checkCancellation()
                        }
                        let categoryId = channel.categoryId ?? ""
                        let catOrdinal = categoryOrdinals[categoryId, default: 0]
                        categoryOrdinals[categoryId] = catOrdinal + 1
                        let payload = try encoder.encode(channel)
                        try db.execute(
                            """
                            INSERT INTO channels(id, category_id, ordinal, category_ordinal, payload)
                            VALUES(?,?,?,?,?)
                            """,
                            [
                                .text(channel.id),
                                .text(categoryId),
                                .integer(Int64(ordinal)),
                                .integer(Int64(catOrdinal)),
                                .blob(payload),
                            ]
                        )
                    }

                    try writeMeta(
                        IPTVIndexedCatalogMeta(
                            fetchedAt: fetchedAt,
                            channelCount: snapshot.channels.count,
                            kind: snapshot.kind,
                            maxConnections: snapshot.maxConnections,
                            providerId: snapshot.providerId,
                            contentFingerprint: fingerprint,
                            accountStatus: snapshot.accountStatus
                        ),
                        database: db
                    )
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as IPTVIndexedCatalogError {
                throw error
            } catch {
                AppLog.warning("IPTVIndexed", "replace failed")
                throw IPTVIndexedCatalogError.unavailable
            }
        }
    }

    // MARK: - Read

    public func meta() throws -> IPTVIndexedCatalogMeta? {
        try readMeta(database: try database())
    }

    public func isFresh(ttl: TimeInterval = defaultTTL, now: Date = .now) throws -> Bool {
        guard let meta = try meta() else { return false }
        return now.timeIntervalSince(meta.fetchedAt) < ttl
    }

    public func categories() throws -> [IPTVCategory] {
        let rows = try database().rows(
            "SELECT id, name FROM categories ORDER BY ordinal"
        )
        return rows.compactMap { row in
            guard let id = row.text(0), let name = row.text(1) else { return nil }
            return IPTVCategory(id: id, name: name)
        }
    }

    public func channelCount(categoryId: String? = nil) throws -> Int {
        let db = try database()
        if let categoryId, categoryId != IPTVCatalogService.allCategoryId {
            let rows = try db.rows(
                "SELECT COUNT(*) FROM channels WHERE category_id = ?",
                [.text(categoryId)]
            )
            return Int(rows.first?.integer(0) ?? 0)
        }
        let rows = try db.rows("SELECT COUNT(*) FROM channels")
        return Int(rows.first?.integer(0) ?? 0)
    }

    /// Index absolu O(1) : `ordinal` (All) ou `category_ordinal` (catégorie).
    public func absoluteIndex(id: String, categoryId: String? = nil) throws -> Int? {
        let db = try database()
        if let categoryId, categoryId != IPTVCatalogService.allCategoryId {
            let rows = try db.rows(
                "SELECT category_ordinal FROM channels WHERE id = ? AND category_id = ? LIMIT 1",
                [.text(id), .text(categoryId)]
            )
            guard let value = rows.first?.integer(0) else { return nil }
            return Int(value)
        }
        let rows = try db.rows(
            "SELECT ordinal FROM channels WHERE id = ? LIMIT 1",
            [.text(id)]
        )
        guard let value = rows.first?.integer(0) else { return nil }
        return Int(value)
    }

    /// Ids paginés (ordre catalogue ou catégorie). `limit` borné à `maximumPageChannels`.
    public func channelIds(
        categoryId: String? = nil,
        offset: Int = 0,
        limit: Int = maximumPageChannels
    ) throws -> [String] {
        try IPTVSignpost.intervalSync("indexed.page") {
            let page = clampedPage(offset: offset, limit: limit)
            let db = try database()
            let rows: [IPTVSQLiteRow]
            if let categoryId, categoryId != IPTVCatalogService.allCategoryId {
                rows = try db.rows(
                    """
                    SELECT id FROM channels
                    WHERE category_id = ?
                    ORDER BY category_ordinal
                    LIMIT ? OFFSET ?
                    """,
                    [.text(categoryId), .integer(Int64(page.limit)), .integer(Int64(page.offset))]
                )
            } else {
                rows = try db.rows(
                    """
                    SELECT id FROM channels
                    ORDER BY ordinal
                    LIMIT ? OFFSET ?
                    """,
                    [.integer(Int64(page.limit)), .integer(Int64(page.offset))]
                )
            }
            return rows.compactMap { $0.text(0) }
        }
    }

    /// Chaînes paginées (decode payload). Même bornes que `channelIds`.
    public func channels(
        categoryId: String? = nil,
        offset: Int = 0,
        limit: Int = maximumPageChannels
    ) throws -> [IPTVChannel] {
        let page = clampedPage(offset: offset, limit: limit)
        let db = try database()
        let rows: [IPTVSQLiteRow]
        if let categoryId, categoryId != IPTVCatalogService.allCategoryId {
            rows = try db.rows(
                """
                SELECT payload FROM channels
                WHERE category_id = ?
                ORDER BY category_ordinal
                LIMIT ? OFFSET ?
                """,
                [.text(categoryId), .integer(Int64(page.limit)), .integer(Int64(page.offset))]
            )
        } else {
            rows = try db.rows(
                """
                SELECT payload FROM channels
                ORDER BY ordinal
                LIMIT ? OFFSET ?
                """,
                [.integer(Int64(page.limit)), .integer(Int64(page.offset))]
            )
        }
        return try rows.map { try decodeChannel($0.blob(0)) }
    }

    /// Charge jusqu’à `maximumPageChannels` ids (ordre d’entrée conservé).
    public func channels(ids: [String]) throws -> [IPTVChannel] {
        guard !ids.isEmpty else { return [] }
        let capped = Array(ids.prefix(Self.maximumPageChannels))
        let db = try database()
        var byId: [String: IPTVChannel] = [:]
        byId.reserveCapacity(capped.count)

        // Chunks pour rester sous la limite de variables SQLite.
        let chunkSize = 200
        var start = 0
        while start < capped.count {
            let end = min(start + chunkSize, capped.count)
            let chunk = Array(capped[start..<end])
            let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            let sql = "SELECT id, payload FROM channels WHERE id IN (\(placeholders))"
            let bindings = chunk.map { IPTVSQLiteValue.text($0) }
            for row in try db.rows(sql, bindings) {
                guard let id = row.text(0) else { continue }
                byId[id] = try decodeChannel(row.blob(1))
            }
            start = end
        }

        return capped.compactMap { byId[$0] }
    }

    // MARK: - Private

    private func clampedPage(offset: Int, limit: Int) -> (offset: Int, limit: Int) {
        let safeOffset = max(0, offset)
        let safeLimit = min(max(1, limit), Self.maximumPageChannels)
        return (safeOffset, safeLimit)
    }

    private func decodeChannel(_ data: Data?) throws -> IPTVChannel {
        guard let data else { throw IPTVIndexedCatalogError.invalidRecord }
        do {
            return try decoder.decode(IPTVChannel.self, from: data)
        } catch {
            throw IPTVIndexedCatalogError.invalidRecord
        }
    }

    private func database() throws -> IPTVSQLiteConnection {
        if let connection { return connection }
        do {
            let db = try IPTVSQLiteConnection(url: url)
            try migrate(db)
            connection = db
            return db
        } catch {
            AppLog.warning("IPTVIndexed", "open failed")
            throw IPTVIndexedCatalogError.unavailable
        }
    }

    private func migrate(_ db: IPTVSQLiteConnection) throws {
        try db.transaction {
            try db.execute(
                """
                CREATE TABLE IF NOT EXISTS meta(
                  key TEXT PRIMARY KEY NOT NULL,
                  value TEXT NOT NULL
                )
                """
            )
            try db.execute(
                """
                CREATE TABLE IF NOT EXISTS categories(
                  id TEXT PRIMARY KEY NOT NULL,
                  ordinal INTEGER NOT NULL,
                  name TEXT NOT NULL
                )
                """
            )
            try db.execute(
                """
                CREATE TABLE IF NOT EXISTS channels(
                  id TEXT PRIMARY KEY NOT NULL,
                  category_id TEXT NOT NULL,
                  ordinal INTEGER NOT NULL,
                  category_ordinal INTEGER NOT NULL,
                  payload BLOB NOT NULL
                )
                """
            )
            try db.execute(
                "CREATE INDEX IF NOT EXISTS channels_all_order ON channels(ordinal)"
            )
            try db.execute(
                "CREATE INDEX IF NOT EXISTS channels_cat_order ON channels(category_id, category_ordinal)"
            )
            try db.execute("PRAGMA user_version=1")
        }
    }

    private enum MetaKey {
        static let fetchedAt = "fetchedAt"
        static let channelCount = "channelCount"
        static let kind = "kind"
        static let maxConnections = "maxConnections"
        static let providerId = "providerId"
        static let headDigest = "headDigest"
        static let tailDigest = "tailDigest"
        static let accountStatus = "accountStatus"
    }

    private func writeMeta(_ meta: IPTVIndexedCatalogMeta, database db: IPTVSQLiteConnection) throws {
        func put(_ key: String, _ value: String) throws {
            try db.execute(
                "INSERT OR REPLACE INTO meta(key, value) VALUES(?,?)",
                [.text(key), .text(value)]
            )
        }
        try put(MetaKey.fetchedAt, String(meta.fetchedAt.timeIntervalSince1970))
        try put(MetaKey.channelCount, String(meta.channelCount))
        try put(MetaKey.kind, meta.kind.rawValue)
        try put(MetaKey.maxConnections, String(meta.maxConnections))
        try put(MetaKey.providerId, meta.providerId)
        try put(MetaKey.headDigest, String(meta.contentFingerprint.headDigest))
        try put(MetaKey.tailDigest, String(meta.contentFingerprint.tailDigest))
        if let status = meta.accountStatus,
           let data = try? jsonEncoder.encode(status),
           let text = String(data: data, encoding: .utf8) {
            try put(MetaKey.accountStatus, text)
        }
    }

    private func readMeta(database db: IPTVSQLiteConnection) throws -> IPTVIndexedCatalogMeta? {
        let rows = try db.rows("SELECT key, value FROM meta")
        guard !rows.isEmpty else { return nil }
        var map: [String: String] = [:]
        map.reserveCapacity(rows.count)
        for row in rows {
            guard let key = row.text(0), let value = row.text(1) else { continue }
            map[key] = value
        }
        guard
            let fetchedRaw = map[MetaKey.fetchedAt], let fetchedInterval = Double(fetchedRaw),
            let countRaw = map[MetaKey.channelCount], let channelCount = Int(countRaw),
            let kindRaw = map[MetaKey.kind], let kind = IPTVSourceKind(rawValue: kindRaw),
            let maxRaw = map[MetaKey.maxConnections], let maxConnections = Int(maxRaw),
            let headRaw = map[MetaKey.headDigest], let head = UInt64(headRaw),
            let tailRaw = map[MetaKey.tailDigest], let tail = UInt64(tailRaw)
        else {
            return nil
        }
        let accountStatus: IPTVAccountStatus? = {
            guard let text = map[MetaKey.accountStatus],
                  let data = text.data(using: .utf8) else { return nil }
            return try? jsonDecoder.decode(IPTVAccountStatus.self, from: data)
        }()
        return IPTVIndexedCatalogMeta(
            fetchedAt: Date(timeIntervalSince1970: fetchedInterval),
            channelCount: channelCount,
            kind: kind,
            maxConnections: maxConnections,
            providerId: map[MetaKey.providerId] ?? "",
            contentFingerprint: IPTVCatalogContentFingerprint(
                channelCount: channelCount,
                headDigest: head,
                tailDigest: tail
            ),
            accountStatus: accountStatus
        )
    }
}
