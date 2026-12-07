import Foundation
#if canImport(zlib)
import zlib
#endif

/// Champ `state.watched` : `{idVidéoAncre}:{longueurAncre}:{base64(zlib(octets))}` (annexe A.7).
///
/// L’ancre est la **dernière** vidéo vue (`last_index_of(true)`), et `longueurAncre` = index + 1
/// — comme `stremio-watched-bitfield`, pas le nombre total d’épisodes.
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
        guard let compressed = Data(base64Encoded: dataPart) else { return nil }
        // Stremio / pako = zlib ; certains clients envoient les octets bruts.
        let inflated = inflate(compressed) ?? compressed
        var bits: [Bool] = []
        bits.reserveCapacity(inflated.count * 8)
        for byte in inflated {
            for bit in 0..<8 {
                bits.append(((byte >> bit) & 1) == 1)
            }
        }
        // Conserve au moins jusqu’à l’ancre ; les bits au-delà du dernier `true` sont faux.
        if length > 0, bits.count > length { bits = Array(bits.prefix(length)) }
        return Parsed(anchorVideoID: anchor, anchorLength: length, bits: bits)
    }

    /// Encode au format Stremio : ancre = dernier épisode vu, longueur = index + 1.
    public static func encode(watchedFlags: [Bool], episodeIDs: [String]) -> String {
        let count = max(watchedFlags.count, episodeIDs.count)
        let flags: [Bool] = (0..<count).map { i in
            i < watchedFlags.count ? watchedFlags[i] : false
        }
        let byteCount = max(1, (flags.count + 7) / 8)
        var bytes = [UInt8](repeating: 0, count: byteCount)
        for i in flags.indices where flags[i] {
            bytes[i / 8] |= UInt8(1 << (i % 8))
        }
        let lastId = flags.lastIndex(of: true) ?? 0
        let anchor: String = {
            if episodeIDs.isEmpty { return "undefined" }
            return episodeIDs[min(lastId, episodeIDs.count - 1)]
        }()
        let anchorLength = max(1, lastId + 1)
        let compressed = deflate(Data(bytes), level: 6) ?? Data(bytes)
        return "\(anchor):\(anchorLength):\(compressed.base64EncodedString())"
    }

    /// Round-trip / tests : ancre fournie (ré-encodée ensuite via le dernier `true` si `episodeIDs` connus).
    public static func encode(anchorVideoID: String, episodeCount: Int, watchedAt: (Int) -> Bool) -> String {
        let flags = (0..<episodeCount).map { watchedAt($0) }
        // Sans liste d’ids, on garde l’ancre demandée et la longueur Stremio (dernier true + 1).
        let byteCount = max(1, (episodeCount + 7) / 8)
        var bytes = [UInt8](repeating: 0, count: byteCount)
        for i in 0..<episodeCount where flags[i] {
            bytes[i / 8] |= UInt8(1 << (i % 8))
        }
        let lastId = flags.lastIndex(of: true) ?? 0
        let anchorLength = max(1, lastId + 1)
        let compressed = deflate(Data(bytes), level: 6) ?? Data(bytes)
        return "\(anchorVideoID):\(anchorLength):\(compressed.base64EncodedString())"
    }

    /// Round-trip helper for tests / writers when the episode order is known.
    public static func encode(anchorVideoID: String, watchedFlags: [Bool]) -> String {
        encode(anchorVideoID: anchorVideoID, episodeCount: watchedFlags.count) { watchedFlags[$0] }
    }

    /// Nombre d’épisodes marqués `true` dans une bitfield brute (0 si absente / illisible).
    public static func watchedCount(_ raw: String?) -> Int {
        guard let parsed = parse(raw) else { return 0 }
        return parsed.bits.reduce(0) { $0 + ($1 ? 1 : 0) }
    }

    /// Marque un épisode vu / non vu et ré-encode. Sans `episodeIDs`, renvoie `raw` inchangé.
    /// Résout l’épisode par id exact **ou** même couple saison/épisode (`tt…` vs `tmdb:…`).
    public static func marking(
        videoID: String,
        watched: Bool,
        raw: String?,
        episodeIDs: [String]
    ) -> String? {
        guard !episodeIDs.isEmpty,
              let idx = resolveAnchorIndex(videoID, in: episodeIDs)
        else { return raw }
        var flags = realign(parsed: parse(raw), episodeIDs: episodeIDs)
        flags[idx] = watched
        return encode(watchedFlags: flags, episodeIDs: episodeIDs)
    }

    /// Marque tous les épisodes d’une saison (ids exacts **ou** couple S/E), laisse les autres inchangés.
    /// Sans `episodeIDs` → `raw` inchangé. Saison sans id correspondant → bitfield réalignée / ré-encodée.
    public static func markingSeason(
        raw: String?,
        episodeIDs: [String],
        inSeason: Int,
        watched: Bool
    ) -> String? {
        guard !episodeIDs.isEmpty else { return raw }
        var flags = realign(parsed: parse(raw), episodeIDs: episodeIDs)
        for i in episodeIDs.indices {
            guard let se = seasonEpisode(from: episodeIDs[i]), se.season == inSeason else { continue }
            flags[i] = watched
        }
        return encode(watchedFlags: flags, episodeIDs: episodeIDs)
    }

    /// Réaligne sur la liste d'épisodes actuelle (offset Stremio `construct_with_videos`).
    /// Si l'ancre est introuvable → essaie un match saison/épisode ; sinon tout à false.
    public static func realign(parsed: Parsed?, episodeIDs: [String]) -> [Bool] {
        var out = Array(repeating: false, count: episodeIDs.count)
        guard let parsed, parsed.anchorLength > 0 else { return out }
        guard let anchorIdx = resolveAnchorIndex(parsed.anchorVideoID, in: episodeIDs) else {
            return out
        }

        // stremio-watched-bitfield: offset = anchor_length - anchor_idx - 1
        let offset = parsed.anchorLength - anchorIdx - 1
        for i in 0..<episodeIDs.count {
            let prev = i + offset
            if prev >= 0, prev < parsed.bits.count {
                out[i] = parsed.bits[prev]
            }
        }
        return out
    }

    /// Index d’ancre : id exact, sinon même couple saison/épisode (`…:S:E`).
    public static func resolveAnchorIndex(_ anchorVideoID: String, in episodeIDs: [String]) -> Int? {
        if let exact = episodeIDs.firstIndex(of: anchorVideoID) { return exact }
        guard let needle = seasonEpisode(from: anchorVideoID) else { return nil }
        return episodeIDs.firstIndex {
            guard let candidate = seasonEpisode(from: $0) else { return false }
            return candidate.season == needle.season && candidate.episode == needle.episode
        }
    }

    /// Derniers segments numériques `season:episode` d’un id vidéo Stremio.
    public static func seasonEpisode(from videoID: String) -> (season: Int, episode: Int)? {
        let parts = videoID.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2,
              let episode = Int(parts[parts.count - 1]),
              let season = Int(parts[parts.count - 2])
        else { return nil }
        return (season, episode)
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
