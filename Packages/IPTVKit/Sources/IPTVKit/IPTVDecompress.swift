import Foundation
import zlib

/// Décompression gzip bornée (flux) pour guides `url-tvg` en `.xml.gz`.
///
/// Le membre gzip est du DEFLATE brut (RFC 1951), pas un flux zlib (RFC 1950).
/// `Compression.Algorithm.zlib` refuse donc un `.xml.gz` réel. `gzread` gère
/// l’en-tête (FLG, nom, CRC) et écrit par blocs de 64 Ko.
public enum IPTVDecompress {
    public enum Error: Swift.Error, Sendable {
        case unreadable
        case truncatedHeader
        case unsupportedCompression
        case inflateFailed
    }

    private static let blockSize = 64 * 1024

    /// Si les 2 premiers octets sont `1f 8b`, inflate vers un fichier temporaire.
    /// Sinon retourne `fileURL` inchangé (XML déjà en clair, fichier vide).
    public static func gunzipIfNeeded(fileURL: URL) throws -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { throw Error.unreadable }
        guard fileSize(fileURL) > 0 else { return fileURL }

        let header = try readPrefix(fileURL, count: 4)
        guard header.count >= 2 else { return fileURL }
        guard header[0] == 0x1f, header[1] == 0x8b else { return fileURL }
        guard header.count >= 3 else { throw Error.truncatedHeader }
        // CM = 8 (deflate). Les autres méthodes gzip sont hors périmètre.
        guard header[2] == 8 else { throw Error.unsupportedCompression }

        let outURL = fm.temporaryDirectory
            .appendingPathComponent("iptv-gunzip-\(UUID().uuidString).xml")
        fm.createFile(atPath: outURL.path, contents: nil)
        let output: FileHandle
        do {
            output = try FileHandle(forWritingTo: outURL)
        } catch {
            try? fm.removeItem(at: outURL)
            throw Error.inflateFailed
        }

        let opened: gzFile? = fileURL.withUnsafeFileSystemRepresentation { pointer in
            guard let pointer else { return nil }
            return gzopen(pointer, "rb")
        }
        guard let gz = opened else {
            try? output.close()
            try? fm.removeItem(at: outURL)
            throw Error.inflateFailed
        }

        var buffer = [UInt8](repeating: 0, count: blockSize)
        var failed = false
        do {
            while true {
                let count = buffer.withUnsafeMutableBytes { raw -> Int32 in
                    guard let base = raw.baseAddress else { return -1 }
                    return gzread(gz, base, UInt32(raw.count))
                }
                if count < 0 {
                    throw Error.inflateFailed
                }
                if count == 0 { break }
                try output.write(contentsOf: Data(buffer.prefix(Int(count))))
            }
        } catch {
            failed = true
        }
        gzclose(gz)
        try? output.close()
        if failed {
            try? fm.removeItem(at: outURL)
            throw Error.inflateFailed
        }
        return outURL
    }

    private static func fileSize(_ url: URL) -> Int {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let number = attributes?[.size] as? NSNumber { return number.intValue }
        if let int = attributes?[.size] as? Int { return int }
        return 0
    }

    private static func readPrefix(_ url: URL, count: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: count) ?? Data()
    }
}
