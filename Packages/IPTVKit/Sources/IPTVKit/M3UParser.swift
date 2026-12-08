import CryptoKit
import Foundation

/// Résultat d’un parse M3U. `tvgURL` vient de l’en-tête seulement (pas le texte intégral).
public struct M3UParseResult: Sendable {
    public var channels: [IPTVChannel]
    /// `url-tvg` ou `x-tvg-url` dans les 20 premières lignes.
    public var tvgURL: URL?

    public init(channels: [IPTVChannel], tvgURL: URL? = nil) {
        self.channels = channels
        self.tvgURL = tvgURL
    }
}

/// Parse fichier, avec le pic du tampon d’entrée (tests mémoire).
struct M3UFileParse: Sendable {
    var channels: [IPTVChannel]
    var tvgURL: URL?
    /// Octets d’entrée retenus au plus fort (tampon de lecture, pas le fichier).
    var peakInputBytes: Int
}

/// Parseur M3U / M3U Plus (EXTINF + URL), en flux sur les octets.
///
/// Politique d’ID (alignée Xtream) : stable entre rechargements — `tvg-id`, sinon `m3u-<sha256[0..8](url\\nnom)>`.
/// Jamais l’index de ligne. Doublons → `#2`, `#3`… ; `epgChannelId` = tvg-id brut.
public enum M3UParser {
    /// Lecture fichier : un chunk, pas le playlist entier.
    static let readBufferBytes = 64 * 1024
    /// Budget octets aligné Plozz — au-delà, import refusé (OOM Apple TV).
    public static let maximumBytes = 128 * 1_024 * 1_024
    public static let maximumEntries = 100_000
    public static let maximumLineBytes = 64 * 1_024

    /// URL guide XMLTV depuis l’en-tête (`url-tvg` ou ancien `x-tvg-url`).
    public static func tvgURL(from text: String) -> URL? {
        (try? parseThrowing(data: Data(text.utf8)))?.tvgURL
    }

    /// Parse hors du thread appelant (typiquement hors MainActor) pour catalogues 10k–20k.
    public static func parseAsync(_ text: String) async throws -> [IPTVChannel] {
        let data = Data(text.utf8)
        return try await Task.detached(priority: .userInitiated) {
            try parseThrowing(data: data).channels
        }.value
    }

    public static func parse(_ text: String) -> [IPTVChannel] {
        (try? parseThrowing(data: Data(text.utf8)))?.channels ?? []
    }

    public static func parse(contentsOf url: URL) throws -> M3UParseResult {
        let parsed = try parseFile(at: url)
        return M3UParseResult(channels: parsed.channels, tvgURL: parsed.tvgURL)
    }

    static func parseFile(at url: URL) throws -> M3UFileParse {
        let byteCount = fileByteCount(url)
        guard byteCount <= maximumBytes else { throw IPTVError.playlistTooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var buffer = LineBuffer()
        let accumulator = Accumulator(byteCount: byteCount)
        var first = true
        while true {
            guard let chunk = try handle.read(upToCount: readBufferBytes), !chunk.isEmpty else { break }
            try feed(chunk, first: &first, buffer: &buffer, accumulator: accumulator, endOfInput: false)
        }
        try feed(Data(), first: &first, buffer: &buffer, accumulator: accumulator, endOfInput: true)
        return accumulator.snapshot()
    }

    static func reservedChannelCapacity(byteCount: Int) -> Int {
        guard byteCount > 0 else { return 16 }
        // ~120 octets par entrée (EXTINF + URL). Plafond = maximumEntries.
        return min(max(byteCount / 120, 16), maximumEntries)
    }

    public static func groups(from channels: [IPTVChannel]) -> [IPTVCategory] {
        var seen: [String: IPTVCategory] = [:]
        var order: [String] = []
        for channel in channels {
            let name = channel.groupTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let name, !name.isEmpty else { continue }
            if seen[name] == nil {
                seen[name] = IPTVCategory(id: name, name: name)
                order.append(name)
            }
        }
        return order.compactMap { seen[$0] }
    }

    // MARK: - Flux

    private static func parseThrowing(data: Data) throws -> M3UFileParse {
        guard data.count <= maximumBytes else { throw IPTVError.playlistTooLarge }
        var buffer = LineBuffer()
        let accumulator = Accumulator(byteCount: data.count)
        var first = true
        var offset = data.startIndex
        while offset < data.endIndex {
            let end = data.index(offset, offsetBy: readBufferBytes, limitedBy: data.endIndex) ?? data.endIndex
            try feed(Data(data[offset..<end]), first: &first, buffer: &buffer, accumulator: accumulator, endOfInput: false)
            offset = end
        }
        try feed(Data(), first: &first, buffer: &buffer, accumulator: accumulator, endOfInput: true)
        return accumulator.snapshot()
    }

    private static func feed(
        _ chunk: Data,
        first: inout Bool,
        buffer: inout LineBuffer,
        accumulator: Accumulator,
        endOfInput: Bool
    ) throws {
        if !chunk.isEmpty {
            let piece = first ? withoutUTF8BOM(chunk) : chunk
            first = false
            buffer.append(piece)
            accumulator.noteBuffer(buffer.count)
            try buffer.drain(last: false) { try accumulator.consume($0) }
            // Après drain : seul le reste (ligne incomplète) compte — un chunk 64 KiB
            // + reliquat ne doit pas lever playlistTooLarge avant découpe des lignes.
            if buffer.count > maximumLineBytes {
                throw IPTVError.playlistTooLarge
            }
            accumulator.noteBuffer(buffer.count)
        }
        if endOfInput {
            try buffer.finish { try accumulator.consume($0) }
            accumulator.noteBuffer(buffer.count)
        }
    }

    private static func fileByteCount(_ url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize { return size }
        guard let raw = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] else { return 0 }
        if let number = raw as? NSNumber { return number.intValue }
        if let int = raw as? Int { return int }
        return 0
    }

    private static func withoutUTF8BOM(_ data: Data) -> Data {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
        guard data.starts(with: bom) else { return data }
        return Data(data.dropFirst(bom.count))
    }

    fileprivate static func trimSpaces(_ raw: ArraySlice<UInt8>) -> ArraySlice<UInt8> {
        var lower = raw.startIndex
        var upper = raw.endIndex
        while lower < upper, isASCIISpace(raw[lower]) {
            lower = raw.index(after: lower)
        }
        while upper > lower {
            let previous = raw.index(before: upper)
            if !isASCIISpace(raw[previous]) { break }
            upper = previous
        }
        return raw[lower..<upper]
    }

    private static func isASCIISpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09
    }

    fileprivate static func decodeLine(_ bytes: ArraySlice<UInt8>) -> String {
        if bytes.isEmpty { return "" }
        if let utf8 = String(bytes: bytes, encoding: .utf8) {
            return utf8
        }
        return String(bytes: bytes, encoding: .isoLatin1) ?? ""
    }

    /// Base id + dédoublonnage local à la playlist.
    fileprivate static func uniqueChannelId(
        tvgId: String?,
        name: String,
        streamURL: URL,
        used: inout Set<String>
    ) -> String {
        let base: String
        if let tvgId, !tvgId.isEmpty {
            base = tvgId
        } else {
            let material = streamURL.absoluteString + "\n" + name
            let digest = SHA256.hash(data: Data(material.utf8))
            let hex = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
            base = "m3u-\(hex)"
        }
        var id = base
        var n = 2
        while used.contains(id) {
            id = "\(base)#\(n)"
            n += 1
        }
        used.insert(id)
        return id
    }

    fileprivate static func displayName(from extinf: String) -> String {
        guard let comma = extinf.lastIndex(of: ",") else { return "Channel" }
        let name = trimASCII(extinf[extinf.index(after: comma)...])
        return name.isEmpty ? "Channel" : name
    }

    private static func trimASCII(_ text: Substring) -> String {
        var lower = text.startIndex
        var upper = text.endIndex
        while lower < upper, text[lower] == " " || text[lower] == "\t" {
            lower = text.index(after: lower)
        }
        while upper > lower {
            let previous = text.index(before: upper)
            if text[previous] != " " && text[previous] != "\t" { break }
            upper = previous
        }
        return String(text[lower..<upper])
    }

    /// `key="value"` puis `key='value'`. Valeur vide → nil, sans essayer l’autre quote.
    fileprivate static func attribute(_ key: String, in line: String) -> String? {
        if let value = quotedValue(key, quote: "\"", in: line) {
            return value.isEmpty ? nil : value
        }
        if let value = quotedValue(key, quote: "'", in: line) {
            return value.isEmpty ? nil : value
        }
        return nil
    }

    private static func quotedValue(_ key: String, quote: Character, in line: String) -> String? {
        let token = key + "=" + String(quote)
        guard let range = line.range(of: token) else { return nil }
        let start = range.upperBound
        guard let end = line[start...].firstIndex(of: quote) else { return nil }
        return String(line[start..<end])
    }
}

private struct LineBuffer {
    var bytes: [UInt8] = []

    var count: Int { bytes.count }

    mutating func append(_ data: Data) {
        guard !data.isEmpty else { return }
        bytes.reserveCapacity(bytes.count + data.count)
        bytes.append(contentsOf: data)
    }

    mutating func drain(last: Bool, emit: (ArraySlice<UInt8>) throws -> Void) throws {
        var start = 0
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 0x0A {
                let end = (index > start && bytes[index - 1] == 0x0D) ? index - 1 : index
                try emit(bytes[start..<end])
                index += 1
                start = index
            } else if byte == 0x0D {
                if index + 1 == bytes.count, !last {
                    break
                }
                try emit(bytes[start..<index])
                if index + 1 < bytes.count, bytes[index + 1] == 0x0A {
                    index += 2
                } else {
                    index += 1
                }
                start = index
            } else {
                index += 1
            }
        }
        if start > 0 {
            bytes.removeFirst(start)
        }
    }

    mutating func finish(emit: (ArraySlice<UInt8>) throws -> Void) throws {
        try drain(last: true, emit: emit)
        if !bytes.isEmpty {
            try emit(bytes[bytes.startIndex..<bytes.endIndex])
            bytes.removeAll(keepingCapacity: false)
        }
    }
}

private final class Accumulator {
    var channels: [IPTVChannel]
    var usedIds: Set<String>
    var pendingName = "Channel"
    var pendingLogo: URL?
    var pendingGroup: String?
    var pendingTvgId: String?
    var tvgURL: URL?
    var headerLines = 0
    var peakInputBytes = 0

    init(byteCount: Int) {
        let capacity = M3UParser.reservedChannelCapacity(byteCount: byteCount)
        channels = []
        channels.reserveCapacity(capacity)
        usedIds = []
        usedIds.reserveCapacity(capacity)
    }

    func noteBuffer(_ count: Int) {
        if count > peakInputBytes { peakInputBytes = count }
    }

    func consume(_ raw: ArraySlice<UInt8>) throws {
        if raw.count > M3UParser.maximumLineBytes {
            throw IPTVError.playlistTooLarge
        }
        let line = M3UParser.decodeLine(M3UParser.trimSpaces(raw))
        if headerLines < 20 {
            headerLines += 1
            if tvgURL == nil, let url = headerURL(in: line) {
                tvgURL = url
            }
        }
        if line.hasPrefix("#EXTINF:") {
            pendingName = M3UParser.displayName(from: line)
            pendingLogo = IPTVLogoURL.resolve(M3UParser.attribute("tvg-logo", in: line))
            pendingGroup = M3UParser.attribute("group-title", in: line)
            pendingTvgId = M3UParser.attribute("tvg-id", in: line)
            return
        }
        if line.isEmpty || line.hasPrefix("#") { return }
        guard let url = URL(string: line) else { return }
        guard channels.count < M3UParser.maximumEntries else {
            throw IPTVError.playlistEntryLimit
        }
        let id = M3UParser.uniqueChannelId(
            tvgId: pendingTvgId,
            name: pendingName,
            streamURL: url,
            used: &usedIds
        )
        channels.append(
            IPTVChannel(
                id: id,
                name: pendingName,
                logoURL: pendingLogo,
                categoryId: pendingGroup,
                groupTitle: pendingGroup,
                streamURL: url,
                epgChannelId: pendingTvgId
            )
        )
        pendingName = "Channel"
        pendingLogo = nil
        pendingGroup = nil
        pendingTvgId = nil
    }

    func snapshot() -> M3UFileParse {
        M3UFileParse(channels: channels, tvgURL: tvgURL, peakInputBytes: peakInputBytes)
    }

    private func headerURL(in line: String) -> URL? {
        guard !line.isEmpty else { return nil }
        let lowered = line.lowercased()
        guard line.hasPrefix("#EXTM3U") || lowered.contains("url-tvg") || lowered.contains("x-tvg-url") else {
            return nil
        }
        guard let value = M3UParser.attribute("url-tvg", in: line) ?? M3UParser.attribute("x-tvg-url", in: line) else {
            return nil
        }
        return URL(string: value)
    }
}
