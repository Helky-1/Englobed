import Foundation

/// Résultat d’un sondage media playlist Twitch (pubs stitchées).
public struct TwitchAdProbeResult: Sendable, Equatable {
    public let isPlayingAd: Bool
    /// `"preroll"` / `"midroll"` si Twitch l’expose.
    public let rollType: String?

    public init(isPlayingAd: Bool, rollType: String? = nil) {
        self.isPlayingAd = isPlayingAd
        self.rollType = rollType
    }

    public static let clear = TwitchAdProbeResult(isPlayingAd: false, rollType: nil)
}

/// Détection des pubs stitchées dans un media playlist HLS Twitch (logique type Xtra / TwitchAdSolutions).
public enum TwitchAdPlaylistParser {
    private static let adTitles: Set<String> = ["amazon", "adform", "dcm"]

    public static func probe(body: String) -> TwitchAdProbeResult {
        let lines = body
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let ranges = dateRanges(from: lines)
        let roll = rollType(from: ranges)
        var lastSegmentIsAd = false

        for line in lines where line.hasPrefix("#EXTINF:") {
            lastSegmentIsAd = isAdTitle(segmentTitle(from: line))
        }

        // En live, le titre du dernier segment (Amazon / Adform / DCM) indique une pub en cours.
        if lastSegmentIsAd {
            return TwitchAdProbeResult(isPlayingAd: true, rollType: roll)
        }
        return .clear
    }

    public static func containsAdMarkers(body: String) -> Bool {
        probe(body: body).isPlayingAd
    }

    private static func segmentTitle(from extinf: String) -> String {
        // `#EXTINF:2.000,live` ou `#EXTINF:2.000,Amazon|…`
        guard let comma = extinf.firstIndex(of: ",") else { return "" }
        let raw = String(extinf[extinf.index(after: comma)...])
        return raw.split(separator: "|", maxSplits: 1).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? raw
    }

    private static func isAdTitle(_ title: String) -> Bool {
        adTitles.contains(title.lowercased())
    }

    private struct DateRange {
        let attributes: [String: String]
    }

    private static func dateRanges(from lines: [String]) -> [DateRange] {
        lines.compactMap { line -> DateRange? in
            guard line.hasPrefix("#EXT-X-DATERANGE:") else { return nil }
            return DateRange(attributes: attributes(from: String(line.dropFirst("#EXT-X-DATERANGE:".count))))
        }
    }

    private static func rollType(from ranges: [DateRange]) -> String? {
        let raw = ranges.compactMap { $0.attributes["X-TV-TWITCH-AD-ROLL-TYPE"] }.first
        guard let raw else { return nil }
        let lowered = raw.lowercased()
        if lowered.contains("pre") { return "preroll" }
        if lowered.contains("mid") { return "midroll" }
        return nil
    }

    private static func attributes(from raw: String) -> [String: String] {
        var result: [String: String] = [:]
        var remaining = raw[...]
        while !remaining.isEmpty {
            while remaining.first?.isWhitespace == true { remaining = remaining.dropFirst() }
            guard let eq = remaining.firstIndex(of: "=") else { break }
            let key = String(remaining[..<eq]).trimmingCharacters(in: .whitespaces)
            remaining = remaining[remaining.index(after: eq)...]
            let value: String
            if remaining.first == "\"" {
                remaining = remaining.dropFirst()
                if let end = remaining.firstIndex(of: "\"") {
                    value = String(remaining[..<end])
                    remaining = remaining[remaining.index(after: end)...]
                } else {
                    value = String(remaining)
                    remaining = ""
                }
            } else if let comma = remaining.firstIndex(of: ",") {
                value = String(remaining[..<comma])
                remaining = remaining[remaining.index(after: comma)...]
            } else {
                value = String(remaining)
                remaining = ""
            }
            if remaining.first == "," { remaining = remaining.dropFirst() }
            if !key.isEmpty { result[key] = value }
        }
        return result
    }
}

/// Sonde périodique d’un media playlist pour l’état pub.
public enum TwitchAdMonitor {
    /// Émet un résultat dès qu’il change (premier sondage immédiat).
    public static func events(
        mediaPlaylistURL: URL,
        headers: [String: String],
        intervalNanoseconds: UInt64 = 2_000_000_000
    ) -> AsyncStream<TwitchAdProbeResult> {
        let url = mediaPlaylistURL
        let headers = headers
        return AsyncStream { continuation in
            let worker = Task {
                var last: TwitchAdProbeResult?
                while !Task.isCancelled {
                    let next = await probeOnce(url: url, headers: headers)
                    if last != next {
                        last = next
                        continuation.yield(next)
                    }
                    try? await Task.sleep(nanoseconds: intervalNanoseconds)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                worker.cancel()
            }
        }
    }

    private static func probeOnce(url: URL, headers: [String: String]) async -> TwitchAdProbeResult {
        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 4
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
            let (data, response) = try await TwitchHTTP.session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let body = String(data: data, encoding: .utf8)
            else {
                return .clear
            }
            return TwitchAdPlaylistParser.probe(body: body)
        } catch {
            return .clear
        }
    }
}
