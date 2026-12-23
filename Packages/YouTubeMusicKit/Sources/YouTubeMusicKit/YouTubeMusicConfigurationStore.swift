import Foundation
import YouTubeKit

public actor YouTubeMusicConfigurationStore {
    private let http: any YouTubeHTTPPerforming
    private let timeToLive: TimeInterval
    private var cached: (version: String, date: Date)?

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        timeToLive: TimeInterval = 6 * 60 * 60
    ) {
        self.http = http
        self.timeToLive = max(0, timeToLive)
    }

    public func clientVersion() async -> String {
        if let cached,
           Date().timeIntervalSince(cached.date) < timeToLive {
            return cached.version
        }
        let version = await YouTubeMusicClient.fetchLiveClientVersion(http: http)
        cached = (version, Date())
        return version
    }

    public func invalidate() {
        cached = nil
    }
}
