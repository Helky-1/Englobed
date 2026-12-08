import Foundation

/// Parse un tableau JSON Xtream (`[{…},{…}]`) en flux : un objet à la fois.
/// Les listes `get_live_streams` / `get_live_categories` ne sont pas paginées —
/// on n’accumule jamais le `Data` de réponse entier en plus du résultat décodé.
struct IPTVJSONArrayStream: Sendable {
    private var started = false
    private var ended = false
    private var expectsValue = true
    private var hasValue = false
    private var depth = 0
    private var quoted = false
    private var escaped = false
    private var record = Data()
    static let maximumRecordBytes = 8 * 1_024 * 1_024
    static let readChunkBytes = 64 * 1_024

    enum StreamError: Error, Equatable {
        case malformed
        case oversizedRecord
    }

    mutating func append(_ data: Data, consume: (Data) throws -> Void) throws {
        for byte in data {
            if depth == 0 {
                if [9, 10, 13, 32].contains(byte) { continue }
                guard !ended else { throw StreamError.malformed }
                if !started {
                    guard byte == 91 else { throw StreamError.malformed } // '['
                    started = true
                } else if byte == 93 { // ']'
                    guard !expectsValue || !hasValue else { throw StreamError.malformed }
                    ended = true
                } else if byte == 44 { // ','
                    guard !expectsValue else { throw StreamError.malformed }
                    expectsValue = true
                } else {
                    guard expectsValue, byte == 123 else { throw StreamError.malformed } // '{'
                    record.append(byte)
                    depth = 1
                    quoted = false
                    escaped = false
                }
                continue
            }
            guard record.count < Self.maximumRecordBytes else { throw StreamError.oversizedRecord }
            record.append(byte)
            if quoted {
                if escaped {
                    escaped = false
                } else if byte == 92 {
                    escaped = true
                } else if byte == 34 {
                    quoted = false
                }
            } else if byte == 34 {
                quoted = true
            } else if byte == 123 || byte == 91 {
                depth += 1
            } else if byte == 125 || byte == 93 {
                depth -= 1
                if depth == 0 {
                    try consume(record)
                    record.removeAll(keepingCapacity: true)
                    expectsValue = false
                    hasValue = true
                }
            }
        }
    }

    func finish() throws {
        guard started, ended, depth == 0 else { throw StreamError.malformed }
    }

    /// Décode un fichier JSON array sans charger tout le contenu en un seul `Data`.
    static func decodeFile<T: Decodable>(
        at url: URL,
        decoder: JSONDecoder = JSONDecoder()
    ) throws -> [T] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var stream = IPTVJSONArrayStream()
        var out: [T] = []
        while true {
            guard let chunk = try handle.read(upToCount: readChunkBytes), !chunk.isEmpty else { break }
            try stream.append(chunk) { record in
                out.append(try decoder.decode(T.self, from: record))
            }
        }
        try stream.finish()
        return out
    }

    /// Décode depuis un `Data` déjà en mémoire (tests / petits payloads).
    static func decodeData<T: Decodable>(
        _ data: Data,
        decoder: JSONDecoder = JSONDecoder()
    ) throws -> [T] {
        var stream = IPTVJSONArrayStream()
        var out: [T] = []
        try stream.append(data) { record in
            out.append(try decoder.decode(T.self, from: record))
        }
        try stream.finish()
        return out
    }
}
