import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeMusicKit
import YouTubeKit

@Test func musicClientPostsInjectedLocale() async throws {
    let http = MockHTTP([.json(jsonString(#"{"contents":{}}"#))])
    let client = YouTubeMusicClient(
        http: http,
        localeProvider: { YouTubeInnerTubeLocale(hl: "fr", gl: "CA") }
    )

    _ = try await client.home()

    let requests = await http.recordedRequests()
    let request = try #require(requests.first)
    let data = try #require(request.httpBody)
    let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let context = try #require((body["context"] as? [String: Any])?["client"] as? [String: Any])
    #expect(context["hl"] as? String == "fr")
    #expect(context["gl"] as? String == "CA")
}
