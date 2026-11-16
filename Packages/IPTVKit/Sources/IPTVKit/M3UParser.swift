import Foundation

/// Parseur M3U / M3U Plus minimal (EXTINF + URL).
public enum M3UParser {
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

    public static func parse(_ text: String) -> [IPTVChannel] {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        var channels: [IPTVChannel] = []
        var pendingName = "Channel"
        var pendingLogo: URL?
        var pendingGroup: String?
        var pendingTvgId: String?
        var index = 0

        for line in lines {
            if line.hasPrefix("#EXTINF:") {
                pendingName = displayName(from: line)
                pendingLogo = attribute("tvg-logo", in: line).flatMap(URL.init(string:))
                pendingGroup = attribute("group-title", in: line)
                pendingTvgId = attribute("tvg-id", in: line)
                continue
            }
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let url = URL(string: line) else { continue }
            index += 1
            let id = pendingTvgId?.isEmpty == false ? pendingTvgId! : "m3u-\(index)"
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

    private static func displayName(from extinf: String) -> String {
        if let comma = extinf.lastIndex(of: ",") {
            let name = String(extinf[extinf.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { return name }
        }
        return "Channel"
    }

    private static func attribute(_ key: String, in line: String) -> String? {
        // tvg-logo="..." or tvg-logo='...'
        let patterns = [
            "\(key)=\"([^\"]*)\"",
            "\(key)='([^']*)'",
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            guard let match = regex.firstMatch(in: line, range: range), match.numberOfRanges > 1,
                  let capture = Range(match.range(at: 1), in: line) else { continue }
            let value = String(line[capture])
            return value.isEmpty ? nil : value
        }
        return nil
    }
}
