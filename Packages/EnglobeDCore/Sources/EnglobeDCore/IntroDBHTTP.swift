import Foundation

/// Session HTTP injectable pour IntroDB (tests sans réseau).
public protocol IntroDBHTTPPerforming: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

public struct IntroDBURLSessionHTTP: IntroDBHTTPPerforming {
    private let session: URLSession

    public init(session: URLSession) {
        self.session = session
    }

    public static func makeEphemeral(
        requestTimeout: TimeInterval = 8,
        resourceTimeout: TimeInterval = 12
    ) -> IntroDBURLSessionHTTP {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = requestTimeout
        config.timeoutIntervalForResource = resourceTimeout
        config.waitsForConnectivity = false
        return IntroDBURLSessionHTTP(session: URLSession(configuration: config))
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

/// Compteur d’appels pour tests (URLProtocol / mock).
public final class IntroDBMockHTTP: IntroDBHTTPPerforming, @unchecked Sendable {
    public struct Response: Sendable {
        public var status: Int
        public var data: Data
        public var headers: [String: String]
        public var error: Error?

        public init(status: Int = 200, data: Data = Data(), headers: [String: String] = [:], error: Error? = nil) {
            self.status = status
            self.data = data
            self.headers = headers
            self.error = error
        }
    }

    private let lock = NSLock()
    private var handlers: [(URLRequest) -> Response]
    public private(set) var requestCount = 0
    public private(set) var requests: [URLRequest] = []

    public init(handlers: [(URLRequest) -> Response] = []) {
        self.handlers = handlers
    }

    public func enqueue(_ handler: @escaping (URLRequest) -> Response) {
        lock.withLock { handlers.append(handler) }
    }

    public func enqueue(status: Int, json: String, headers: [String: String] = [:]) {
        enqueue { _ in
            Response(status: status, data: Data(json.utf8), headers: headers)
        }
    }

    /// Délai artificiel (tests de dédup en vol).
    public var artificialDelayMs: UInt64 = 0

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let (handler, delay) = takeNext(request)

        if delay > 0 {
            try await Task.sleep(for: .milliseconds(delay))
        }

        let response = handler?(request) ?? Response(status: 404, data: Data())
        if let error = response.error {
            throw error
        }
        let url = request.url ?? URL(string: "https://api.introdb.app/segments")!
        let http = HTTPURLResponse(
            url: url,
            statusCode: response.status,
            httpVersion: "HTTP/1.1",
            headerFields: response.headers
        )!
        return (response.data, http)
    }

    /// Garde `NSLock` hors contexte async (requis Xcode 27+).
    private func takeNext(_ request: URLRequest) -> (handler: ((URLRequest) -> Response)?, delay: UInt64) {
        lock.withLock {
            requestCount += 1
            requests.append(request)
            let handler: ((URLRequest) -> Response)? = handlers.isEmpty ? nil : handlers.removeFirst()
            return (handler, artificialDelayMs)
        }
    }
}
