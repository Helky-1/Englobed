import CryptoKit
import Foundation

/// Parseur M3U / M3U Plus minimal (EXTINF + URL).
///
/// Politique d’ID (alignée Xtream) : stable entre rechargements — `tvg-id`, sinon `m3u-<sha256[0..8](url\\nnom)>`.
/// Jamais l’index de ligne. Doublons → `#2`, `#3`… ; `epgChannelId` = tvg-id brut.
public enum M3UParser {
    /// Regex précompilées pour les attributs EXTINF / en-tête (évite recompilation × N chaînes).
    private static let attributeRegexes: [String: (dq: NSRegularExpression, sq: NSRegularExpression)] = {
        let keys = ["tvg-logo", "group-title", "tvg-id", "url-tvg", "x-tvg-url"]
        var map: [String: (dq: NSRegularExpression, sq: NSRegularExpression)] = [:]
        for key in keys {
            let dq = try? NSRegularExpression(pattern: "\(key)=\"([^\"]*)\"")
            let sq = try? NSRegularExpression(pattern: "\(key)='([^']*)'")
            if let dq, let sq {
                map[key] = (dq, sq)
            }
        }
        return map
    }()

    /// URL guide XMLTV depuis l’en-tête (`url-tvg` ou ancien `x-tvg-url`).
    public static func tvgURL(from text: String) -> URL? {
        for line in text.split(whereSeparator: \.isNewline).prefix(20) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("#EXTM3U") || trimmed.lowercased().contains("url-tvg")
                    || trimmed.lowercased().contains("x-tvg-url") else { continue }
            if let value = attribute("url-tvg", in: String(trimmed))
                ?? attribute("x-tvg-url", in: String(trimmed)),
               let url = URL(string: value) {
                return url
            }
        }
        return nil
    }

    /// Parse hors du thread appelant (typiquement hors MainActor) pour catalogues 10k–20k.
    public static func parseAsync(_ text: String) async -> [IPTVChannel] {
        await Task.detached(priority: .userInitiated) {
            parse(text)
        }.value
    }

    public static func parse(_ text: String) -> [IPTVChannel] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false)

        var channels: [IPTVChannel] = []
        channels.reserveCapacity(min(normalized.count / 64, 32_768))
        var pendingName = "Channel"
        var pendingLogo: URL?
        var pendingGroup: String?
        var pendingTvgId: String?
        var usedIds = Set<String>()

        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXTINF:") {
                pendingName = displayName(from: line)
                pendingLogo = attribute("tvg-logo", in: line).flatMap(URL.init(string:))
                pendingGroup = attribute("group-title", in: line)
                pendingTvgId = attribute("tvg-id", in: line)
                continue
            }
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let url = URL(string: line) else { continue }
            // Id stable : tvg-id s’il est présent, sinon hash court (URL flux + nom). Jamais l’index.
            // Doublons (même tvg-id ou même hash) → suffixe #2, #3… ; epgChannelId reste le tvg-id brut.
            let id = uniqueChannelId(tvgId: pendingTvgId, name: pendingName, streamURL: url, used: &usedIds)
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
        return channels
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

    /// Base id + dédoublonnage local à la playlist.
    private static func uniqueChannelId(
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

    private static func displayName(from extinf: String) -> String {
        if let comma = extinf.lastIndex(of: ",") {
            let name = String(extinf[extinf.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { return name }
        }
        return "Channel"
    }

    private static func attribute(_ key: String, in line: String) -> String? {
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        if let pair = attributeRegexes[key] {
            for regex in [pair.dq, pair.sq] {
                if let match = regex.firstMatch(in: line, range: range), match.numberOfRanges > 1,
                   let capture = Range(match.range(at: 1), in: line) {
                    let value = String(line[capture])
                    return value.isEmpty ? nil : value
                }
            }
            return nil
        }
        // Repli rare (clé hors table précompilée).
        for pattern in ["\(key)=\"([^\"]*)\"", "\(key)='([^']*)'"] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            guard let match = regex.firstMatch(in: line, range: range), match.numberOfRanges > 1,
                  let capture = Range(match.range(at: 1), in: line) else { continue }
            let value = String(line[capture])
            return value.isEmpty ? nil : value
        }
        return nil
    }
}
