import Foundation
import SQLite3

/// Valeurs liées pour les statements SQLite (catalogue indexé uniquement).
enum IPTVSQLiteValue: Sendable {
    case null
    case integer(Int64)
    case text(String)
    case blob(Data)
}

/// Erreurs bas niveau SQLite (propagées / mappées par le store).
enum IPTVSQLiteError: Error, Equatable, Sendable {
    case openFailed(Int32)
    case prepareFailed(Int32)
    case stepFailed(Int32)
    case bindFailed(Int32)
    case unavailable
}

/// Connexion SQLite3 minimale (WAL) — usage exclusif depuis `IPTVIndexedCatalogStore`.
final class IPTVSQLiteConnection {
    private var handle: OpaquePointer?
    private let url: URL

    init(url: URL) throws {
        self.url = url
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let code = url.path.withCString { path in
            sqlite3_open_v2(path, &db, flags, nil)
        }
        guard code == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw IPTVSQLiteError.openFailed(code)
        }
        handle = db
        sqlite3_busy_timeout(db, 5_000)
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA synchronous=NORMAL")
        try execute("PRAGMA temp_store=MEMORY")
        try execute("PRAGMA foreign_keys=ON")
    }

    deinit {
        if let handle {
            sqlite3_close(handle)
        }
    }

    func close() {
        guard let handle else { return }
        sqlite3_close(handle)
        self.handle = nil
    }

    func execute(_ sql: String, _ bindings: [IPTVSQLiteValue] = []) throws {
        let statement = try prepare(sql, bindings)
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
            sqlite3_finalize(statement)
        }
        let code = sqlite3_step(statement)
        guard code == SQLITE_DONE || code == SQLITE_ROW else {
            throw IPTVSQLiteError.stepFailed(code)
        }
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try body()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func rows(_ sql: String, _ bindings: [IPTVSQLiteValue] = []) throws -> [IPTVSQLiteRow] {
        let statement = try prepare(sql, bindings)
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
            sqlite3_finalize(statement)
        }
        var result: [IPTVSQLiteRow] = []
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { break }
            guard code == SQLITE_ROW else { throw IPTVSQLiteError.stepFailed(code) }
            result.append(IPTVSQLiteRow(statement: statement))
        }
        return result
    }

    private func prepare(_ sql: String, _ bindings: [IPTVSQLiteValue]) throws -> OpaquePointer {
        guard let handle else { throw IPTVSQLiteError.unavailable }
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard code == SQLITE_OK, let statement else {
            throw IPTVSQLiteError.prepareFailed(code)
        }
        for (index, value) in bindings.enumerated() {
            let bindIndex = Int32(index + 1)
            let bindCode: Int32
            switch value {
            case .null:
                bindCode = sqlite3_bind_null(statement, bindIndex)
            case .integer(let number):
                bindCode = sqlite3_bind_int64(statement, bindIndex, number)
            case .text(let text):
                bindCode = sqlite3_bind_text(statement, bindIndex, text, -1, SQLITE_TRANSIENT)
            case .blob(let data):
                bindCode = data.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(
                        statement,
                        bindIndex,
                        buffer.baseAddress,
                        Int32(buffer.count),
                        SQLITE_TRANSIENT
                    )
                }
            }
            guard bindCode == SQLITE_OK else {
                sqlite3_finalize(statement)
                throw IPTVSQLiteError.bindFailed(bindCode)
            }
        }
        return statement
    }
}

/// Ligne lue (copie immédiate des colonnes — le statement peut être finalisé ensuite).
struct IPTVSQLiteRow {
    private let integers: [Int64?]
    private let texts: [String?]
    private let blobs: [Data?]

    init(statement: OpaquePointer) {
        let count = Int(sqlite3_column_count(statement))
        var integers: [Int64?] = []
        var texts: [String?] = []
        var blobs: [Data?] = []
        integers.reserveCapacity(count)
        texts.reserveCapacity(count)
        blobs.reserveCapacity(count)
        for i in 0..<count {
            let index = Int32(i)
            switch sqlite3_column_type(statement, index) {
            case SQLITE_INTEGER:
                integers.append(sqlite3_column_int64(statement, index))
                texts.append(nil)
                blobs.append(nil)
            case SQLITE_TEXT:
                integers.append(nil)
                if let cString = sqlite3_column_text(statement, index) {
                    texts.append(String(cString: cString))
                } else {
                    texts.append(nil)
                }
                blobs.append(nil)
            case SQLITE_BLOB:
                integers.append(nil)
                texts.append(nil)
                let bytes = sqlite3_column_bytes(statement, index)
                if bytes > 0, let pointer = sqlite3_column_blob(statement, index) {
                    blobs.append(Data(bytes: pointer, count: Int(bytes)))
                } else {
                    blobs.append(Data())
                }
            default:
                integers.append(nil)
                texts.append(nil)
                blobs.append(nil)
            }
        }
        self.integers = integers
        self.texts = texts
        self.blobs = blobs
    }

    func integer(_ column: Int) -> Int64? {
        guard integers.indices.contains(column) else { return nil }
        return integers[column]
    }

    func text(_ column: Int) -> String? {
        guard texts.indices.contains(column) else { return nil }
        return texts[column]
    }

    func blob(_ column: Int) -> Data? {
        guard blobs.indices.contains(column) else { return nil }
        return blobs[column]
    }
}

/// Copie les bindings texte/blob (le pointeur Swift peut disparaître après le call).
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
