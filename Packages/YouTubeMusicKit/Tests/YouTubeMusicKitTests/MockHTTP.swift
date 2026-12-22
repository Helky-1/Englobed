import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import YouTubeKit

/// Mock HTTP hérité du pattern YouTubeKitTests : étapes scriptées, requêtes enregistrées.
actor MockHTTP: YouTubeHTTPPerforming {
    enum Step {
        case json(Data, status: Int = 200)
        case transport
    }

    private var steps: [Step]
    private var requests: [URLRequest] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard !steps.isEmpty else { throw URLError(.badServerResponse) }
        let step = steps.removeFirst()
        switch step {
        case .transport:
            throw URLError(.notConnectedToInternet)
        case .json(let data, let status):
            guard let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else {
                throw URLError(.badServerResponse)
            }
            return (data, response)
        }
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

func json(_ value: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: value)
}

func jsonString(_ value: String) -> Data {
    Data(value.utf8)
}
