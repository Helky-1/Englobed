import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public actor SponsorBlockClient {
    public static let endpoint = "https://sponsor.ajay.app/api/skipSegments"

    private struct CacheEntry {
        let date: Date
        let segments: [SponsorBlockSegment]
    }

    private let http: any YouTubeHTTPPerforming
    private let cacheTTL: TimeInterval
    private let cacheLimit: Int
    private var cache: [String: CacheEntry] = [:]

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        cacheTTL: TimeInterval = 6 * 60 * 60,
        cacheLimit: Int = 50
    ) {
        self.http = http
        self.cacheTTL = max(0, cacheTTL)
        self.cacheLimit = max(1, cacheLimit)
    }

    public func segments(
        for videoID: YouTubeVideoID,
        categories: Set<SponsorBlockCategory>
    ) async -> [SponsorBlockSegment] {
        guard !categories.isEmpty else { return [] }
        let key = cacheKey(for: videoID, categories: categories)
        if let entry = cache[key], Date().timeIntervalSince(entry.date) < cacheTTL {
            return entry.segments
        }
        do {
            var components = URLComponents(string: Self.endpoint)
            let categoryList = categories.map(\.wireValue).sorted().map { "\"\($0)\"" }.joined(separator: ",")
            components?.queryItems = [
                URLQueryItem(name: "videoID", value: videoID.rawValue),
                URLQueryItem(name: "categories", value: "[\(categoryList)]"),
            ]
            guard let url = components?.url else { return [] }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await http.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return [] }
            if httpResponse.statusCode == 404 {
                store([], for: key)
                return []
            }
            guard (200..<300).contains(httpResponse.statusCode), data.count <= 64 * 1024 else {
                return []
            }
            let segments = parse(data, categories: categories)
            store(segments, for: key)
            return segments
        } catch {
            return []
        }
    }

    private func parse(_ data: Data, categories: Set<SponsorBlockCategory>) -> [SponsorBlockSegment] {
        guard let values = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        return values.compactMap { value in
            guard let object = value as? [String: Any],
                  let bounds = object["segment"] as? [Double],
                  bounds.count == 2,
                  let rawCategory = object["category"] as? String,
                  let category = SponsorBlockCategory(wireValue: rawCategory),
                  categories.contains(category),
                  bounds[0].isFinite,
                  bounds[1].isFinite,
                  bounds[0] >= 0,
                  bounds[1] > bounds[0] else { return nil }
            return SponsorBlockSegment(
                category: category,
                start: bounds[0],
                end: bounds[1]
            )
        }
    }

    private func cacheKey(
        for videoID: YouTubeVideoID,
        categories: Set<SponsorBlockCategory>
    ) -> String {
        let categoryList = categories.map(\.wireValue).sorted().joined(separator: ",")
        return "\(videoID.rawValue)|\(categoryList)"
    }

    private func store(_ segments: [SponsorBlockSegment], for key: String) {
        cache[key] = CacheEntry(date: Date(), segments: segments)
        let now = Date()
        let expired = cache.filter { now.timeIntervalSince($0.value.date) >= cacheTTL }.map(\.key)
        for key in expired {
            cache.removeValue(forKey: key)
        }
        let excess = cache.count - cacheLimit
        guard excess > 0 else { return }
        let oldest = cache.sorted { $0.value.date < $1.value.date }.prefix(excess)
        for (key, _) in oldest {
            cache.removeValue(forKey: key)
        }
    }
}
