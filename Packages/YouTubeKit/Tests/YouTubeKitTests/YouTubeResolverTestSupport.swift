import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

actor MockHTTP: YouTubeHTTPPerforming {
    enum Step {
        case json(Data, status: Int = 200)
        case text(String, status: Int = 200)
        case transport
    }

    private var steps: [Step]
    private var requests: [URLRequest] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard let url = request.url else { throw URLError(.badServerResponse) }
        guard !steps.isEmpty else { throw URLError(.badServerResponse) }
        let step = steps.removeFirst()
        switch step {
        case .transport:
            throw URLError(.notConnectedToInternet)
        case .json(let data, let status):
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else {
                throw URLError(.badServerResponse)
            }
            return (data, response)
        case .text(let text, let status):
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else {
                throw URLError(.badServerResponse)
            }
            return (Data(text.utf8), response)
        }
    }

    func recordedRequests() -> [URLRequest] {
        requests.filter { $0.url?.path.hasSuffix("/player") == true }
    }

    func allRecordedRequests() -> [URLRequest] {
        requests
    }
}

final class MockReporter: YouTubePlaybackReporting, @unchecked Sendable {
    private let lock = NSLock()
    private var attempts: [YouTubePlaybackAttempt] = []
    private var events: [YouTubeDiagnosticEvent] = []

    func record(_ attempt: YouTubePlaybackAttempt) {
        lock.lock()
        attempts.append(attempt)
        lock.unlock()
    }

    func record(event: YouTubeDiagnosticEvent) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    func recordedAttempts() -> [YouTubePlaybackAttempt] {
        lock.lock()
        defer { lock.unlock() }
        return attempts
    }

    func recordedEvents() -> [YouTubeDiagnosticEvent] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

func json(_ value: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: value)
}

func client(_ name: String, hls: Bool) -> YouTubeClientProfile {
    YouTubeClientProfile(
        name: name,
        id: name == "FIRST" ? "1" : "2",
        version: "1.0",
        userAgent: "TestAgent/1.0",
        prefersHLS: hls
    )
}

let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

let testHLSManifest = """
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="English",URI="audio/en.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=500000,RESOLUTION=640x360,AUDIO="audio"
360/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1200000,RESOLUTION=1280x720,AUDIO="audio"
720/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=4000000,RESOLUTION=1920x1080,AUDIO="audio"
1080/index.m3u8
#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=100000,RESOLUTION=1280x720,URI="iframe.m3u8"
"""
