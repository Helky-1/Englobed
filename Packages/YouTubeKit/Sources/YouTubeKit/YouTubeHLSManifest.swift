import Foundation

public enum YouTubeHLSManifest {
    public static func qualityOptions(from manifest: String, baseURL: URL) -> [YouTubeQualityOption] {
        parse(manifest, baseURL: baseURL).renditions.map { $0.option }
    }

    public static func filteredManifest(
        from manifest: String,
        baseURL: URL,
        selectedID: String
    ) -> String? {
        let parsed = parse(manifest, baseURL: baseURL)
        guard let selected = parsed.renditions.first(where: { $0.option.id == selectedID }) else {
            return nil
        }
        var lines = ["#EXTM3U"]
        lines.append(contentsOf: parsed.shared.map { rewriteURIAttribute(in: $0, baseURL: baseURL) })
        lines.append(rewriteURIAttribute(in: selected.line, baseURL: baseURL))
        lines.append(selected.option.url.absoluteString)
        return lines.joined(separator: "\n") + "\n"
    }

    public static func writeFilteredManifest(
        from manifest: String,
        baseURL: URL,
        selectedID: String,
        directory: URL
    ) throws -> URL {
        guard let body = filteredManifest(from: manifest, baseURL: baseURL, selectedID: selectedID) else {
            throw YouTubeError.noPlayableStream
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let cutoff = Date.now.addingTimeInterval(-12 * 3600)
        if let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) {
            for file in files {
                let values = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                let date = values?.contentModificationDate ?? .distantPast
                if date < cutoff { try? FileManager.default.removeItem(at: file) }
            }
        }
        let file = directory.appendingPathComponent("youtube-\(UUID().uuidString).m3u8")
        try body.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    private static func parse(
        _ manifest: String,
        baseURL: URL
    ) -> (shared: [String], renditions: [(line: String, option: YouTubeQualityOption)]) {
        let lines = manifest.split(whereSeparator: \.isNewline).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
        var shared: [String] = []
        var renditions: [(line: String, option: YouTubeQualityOption)] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                guard index + 1 < lines.count, !lines[index + 1].hasPrefix("#"),
                      let url = URL(string: lines[index + 1], relativeTo: baseURL)?.absoluteURL else {
                    index += 1
                    continue
                }
                let attributes = attributes(in: line)
                let height = height(from: attributes["RESOLUTION"])
                let bitrate = attributes["BANDWIDTH"].flatMap(Int.init)
                let option = YouTubeQualityOption(
                    id: "hls-\(renditions.count)-\(height ?? 0)-\(bitrate ?? 0)",
                    url: url,
                    kind: .hls,
                    height: height,
                    bitrate: bitrate,
                    qualityLabel: height.map { "\($0)p" }
                )
                renditions.append((line: line, option: option))
                index += 2
                continue
            }
            if line.hasPrefix("#EXT-X-I-FRAME-STREAM-INF:")
                || line.hasPrefix("#EXT-X-CONTENT-STEERING:") {
                index += 1
                continue
            }
            if line.hasPrefix("#EXT-X-MEDIA:"), attributes(in: line)["TYPE"] == "VIDEO" {
                index += 1
                continue
            }
            if !line.isEmpty, line != "#EXTM3U", line.hasPrefix("#") {
                shared.append(line)
            }
            index += 1
        }
        return (shared: shared, renditions: renditions)
    }

    private static func height(from resolution: String?) -> Int? {
        guard let components = resolution?.split(separator: "x"), components.count == 2 else {
            return nil
        }
        return Int(components[1])
    }

    private static func attributes(in line: String) -> [String: String] {
        let payload = line.split(separator: ":", maxSplits: 1).last.map(String.init) ?? ""
        var parts: [String] = []
        var current = ""
        var quoted = false
        for character in payload {
            if character == "\"" {
                quoted.toggle()
                current.append(character)
            } else if character == ",", !quoted {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        parts.append(current)
        var result: [String: String] = [:]
        for part in parts {
            guard let separator = part.firstIndex(of: "=") else { continue }
            let key = part[..<separator].trimmingCharacters(in: .whitespaces)
            var value = part[part.index(after: separator)...].trimmingCharacters(in: .whitespaces)
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }
            result[key] = value
        }
        return result
    }

    private static func rewriteURIAttribute(in line: String, baseURL: URL) -> String {
        guard let start = line.range(of: "URI=\"") else { return line }
        let valueStart = start.upperBound
        guard let end = line[valueStart...].firstIndex(of: "\"") else { return line }
        let rawValue = String(line[valueStart..<end])
        guard let url = URL(string: rawValue, relativeTo: baseURL)?.absoluteURL else { return line }
        var copy = line
        copy.replaceSubrange(valueStart..<end, with: url.absoluteString)
        return copy
    }
}
