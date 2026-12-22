import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private struct StubAuthorizationProvider: YouTubeInnerTubeAuthorizationProviding {
    let authorization: YouTubeInnerTubeAuthorization?

    func innerTubeAuthorization() async throws -> YouTubeInnerTubeAuthorization? {
        authorization
    }
}

private actor AuthorizationMockHTTP: YouTubeHTTPPerforming {
    private let data: Data
    private var requests: [URLRequest] = []

    init(_ data: Data) {
        self.data = data
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        )!
        return (data, response)
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

@Test func discoveryClientUsesInjectedTVHTML5Authorization() async throws {
    let authorization = YouTubeInnerTubeAuthorization(
        accessToken: "unit-test-token",
        clientName: "TVHTML5",
        clientID: "7",
        clientVersion: "7.20260101.00.00",
        baseURL: URL(string: "https://youtubei.googleapis.com/youtubei/v1")!
    )
    let provider = StubAuthorizationProvider(authorization: authorization)
    let http = AuthorizationMockHTTP(Data(#"{"contents": []}"#.utf8))
    let client = YouTubeDiscoveryClient(
        http: http,
        clientVersion: "2.20250101.00.00",
        authorizationProvider: provider
    )

    _ = try await client.searchPage("public query")

    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    let request = requests[0]
    #expect(request.url?.host == "youtubei.googleapis.com")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer unit-test-token")
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Name") == "7")
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Version") == "7.20260101.00.00")
    #expect(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.contains {
        $0.name == "key"
    } == false)
    let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    let context = (body["context"] as? [String: Any])?["client"] as? [String: Any]
    #expect(context?["clientName"] as? String == "TVHTML5")
    #expect(context?["clientVersion"] as? String == "7.20260101.00.00")
}
