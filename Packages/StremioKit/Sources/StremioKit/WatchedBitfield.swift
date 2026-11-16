import Foundation
#if canImport(zlib)
import zlib
#endif

/// Champ `state.watched` : `{idVidéoAncre}:{longueurAncre}:{base64(zlib(octets))}` (annexe A.7).
public enum WatchedBitfield {
    public struct Parsed: Equatable, Sendable {
        public var anchorVideoID: String
        public var anchorLength: Int
        public var bits: [Bool]
    }

    /// Découpe depuis la fin (l'ancre peut contenir des `:`).
    public static func parse(_ raw: String?) -> Parsed? {
        guard let raw, !raw.isEmpty else { return nil }
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3,
              let length = Int(parts[parts.count - 2]),
              length >= 0
        else { return nil }
        let dataPart = parts[parts.count - 1]
        let anchor = parts.dropLast(2).joined(separator: ":")
        guard let compressed = Data(base64Encoded: dataPart),
              let inflated = inflate(compressed)
        else { return nil }
        var bits: [Bool] = []
        bits.reserveCapacity(inflated.count * 8)
        for byte in inflated {
            for bit in 0..<8 {
                bits.append(((byte >> bit) & 1) == 1)
            }
        }
        if bits.count > length { bits = Array(bits.prefix(length)) }
        return Parsed(anchorVideoID: anchor, anchorLength: length, bits: bits)
    }

    public static func encode(anchorVideoID: String, episodeCount: Int, watchedAt: (Int) -> Bool) -> String {
        let byteCount = max(1, (episodeCount + 7) / 8)
        var bytes = [UInt8](repeating: 0, count: byteCount)
        for i in 0..<episodeCount where watchedAt(i) {
            bytes[i / 8] |= UInt8(1 << (i % 8))
        }
        let compressed = deflate(Data(bytes), level: 6) ?? Data(bytes)
        return "\(anchorVideoID):\(episodeCount):\(compressed.base64EncodedString())"
    }

    /// Round-trip helper for tests / writers when the episode order is known.
    public static func encode(anchorVideoID: String, watchedFlags: [Bool]) -> String {
        encode(anchorVideoID: anchorVideoID, episodeCount: watchedFlags.count) { watchedFlags[$0] }
    }

    /// Réaligne sur la liste d'épisodes actuelle. Si l'ancre est introuvable → champ vide.
    public static func realign(parsed: Parsed?, episodeIDs: [String]) -> [Bool] {
        var out = Array(repeating: false, count: episodeIDs.count)
        guard let parsed,
              let newAnchor = episodeIDs.firstIndex(of: parsed.anchorVideoID),
              parsed.anchorLength > 0
        else { return out }

        // bits[i] was episode i in a list of `anchorLength` where the anchor sat at some index.
        // Without the old list we assume the anchor was at the same relative position: if lengths
        // match, indices map 1:1; otherwise map by offset from the anchor bit when we can infer it.
        if parsed.anchorLength == episodeIDs.count {
            for i in 0..<min(parsed.bits.count, out.count) {
                out[i] = parsed.bits[i]
            }
            return out
        }

        // Infer old anchor index as min(newAnchor, anchorLength-1) when lists grew/shrank from the end.
        let oldAnchor = min(newAnchor, parsed.anchorLength - 1)
        for newIdx in 0..<episodeIDs.count {
            let oldIdx = newIdx - newAnchor + oldAnchor
            if oldIdx >= 0, oldIdx < parsed.bits.count {
                out[newIdx] = parsed.bits[oldIdx]
            }
        }
        return out
    }

    // MARK: - zlib

    private static func deflate(_ data: Data, level: Int32) -> Data? {
        #if canImport(zlib)
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        var status = deflateInit_(&stream, level, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { return nil }
        defer { deflateEnd(&stream) }
        return data.withUnsafeBytes { src -> Data? in
            guard let base = src.bindMemory(to: Bytef.self).baseAddress else { return nil }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(src.count)
            let chunk = 16384
            var output = Data()
            repeat {
                var buffer = [Bytef](repeating: 0, count: chunk)
                let written = buffer.withUnsafeMutableBufferPointer { dest -> Int in
                    stream.next_out = dest.baseAddress
                    stream.avail_out = uInt(chunk)
                    status = zlib.deflate(&stream, Z_FINISH)
                    return chunk - Int(stream.avail_out)
                }
                output.append(contentsOf: buffer.prefix(written))
            } while status == Z_OK
            return status == Z_STREAM_END ? output : nil
        }
        #else
        return data
        #endif
    }

    private static func inflate(_ data: Data) -> Data? {
        #if canImport(zlib)
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        var status = inflateInit_(&stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { return nil }
        defer { inflateEnd(&stream) }
        return data.withUnsafeBytes { src -> Data? in
            guard let base = src.bindMemory(to: Bytef.self).baseAddress else { return nil }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(src.count)
            let chunk = 16384
            var output = Data()
            repeat {
                var buffer = [Bytef](repeating: 0, count: chunk)
                let written = buffer.withUnsafeMutableBufferPointer { dest -> Int in
                    stream.next_out = dest.baseAddress
                    stream.avail_out = uInt(chunk)
                    status = zlib.inflate(&stream, Z_NO_FLUSH)
                    return chunk - Int(stream.avail_out)
                }
                output.append(contentsOf: buffer.prefix(written))
            } while status == Z_OK
            return status == Z_STREAM_END ? output : nil
        }
        #else
        return data
        #endif
    }
}
