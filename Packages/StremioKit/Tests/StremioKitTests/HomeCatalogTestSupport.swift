import Foundation
import Testing
@testable import StremioKit

// MARK: - Home SWR

func catalogMetasJSON(id: String, name: String) -> Data {
    Data("{\"metas\":[{\"id\":\"\(id)\",\"type\":\"movie\",\"name\":\"\(name)\"}]}".utf8)
}

func homeCatalogFixture(host: String) -> (addon: InstalledAddon, url: URL) {
    let base = "https://\(host)"
    let manifest = AddonManifest(
        id: "com.\(host)",
        name: "Addon",
        version: "1.0.0",
        catalogs: [AddonCatalog(type: "movie", id: "top", name: "Top")]
    )
    let addon = InstalledAddon(
        transportURL: "\(base)/manifest.json",
        baseURL: base,
        manifest: manifest
    )
    let url = AddonURLBuilder.catalog(base: base, type: "movie", catalogID: "top")!
    return (addon, url)
}

func isolatedCatalogCache() -> (cache: CatalogPageCache, root: URL) {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("englobed-catalog-\(UUID().uuidString)", isDirectory: true)
    return (CatalogPageCache(cachesDirectory: root), root)
}

func homeCatalogService(cache: CatalogPageCache) -> LiveCatalogService {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [HomeCatalogHTTPStub.self]
    let session = URLSession(configuration: config)
    return LiveCatalogService(session: session, timeout: 5, homeConcurrency: 2, cache: cache)
}

final class YieldGate: @unchecked Sendable {
    private let lock = NSLock()
    nonisolated(unsafe) private var continuation: CheckedContinuation<Void, Never>?
    nonisolated(unsafe) private var open = false

    func wait() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                self.lock.lock()
                if self.open {
                    self.lock.unlock()
                    c.resume()
                    return
                }
                self.continuation = c
                self.lock.unlock()
            }
        } onCancel: {
            self.release()
        }
    }

    func release() {
        lock.lock()
        open = true
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume()
    }

    func wait(timeout: Duration) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                await self.wait()
                return true
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return false
            }
            let won = await group.next() ?? false
            group.cancelAll()
            return won
        }
    }
}

final class HomeRowLog: @unchecked Sendable {
    private let lock = NSLock()
    nonisolated(unsafe) private var items: [(order: Int, ids: [String])] = []

    func add(order: Int, ids: [String]) {
        lock.lock()
        items.append((order, ids))
        lock.unlock()
    }

    func snapshot() -> [(order: Int, ids: [String])] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

final class HomeCatalogHTTPStub: URLProtocol, @unchecked Sendable {
    struct Route: Sendable {
        var status: Int
        var body: Data
        var hold: (@Sendable () async -> Void)?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var routes: [String: Route] = [:]
    nonisolated(unsafe) private static var hits: [String: Int] = [:]

    static func install(_ url: URL, status: Int, body: Data, hold: (@Sendable () async -> Void)? = nil) {
        lock.lock()
        routes[url.absoluteString] = Route(status: status, body: body, hold: hold)
        hits[url.absoluteString] = 0
        lock.unlock()
    }

    static func remove(_ url: URL) {
        lock.lock()
        routes.removeValue(forKey: url.absoluteString)
        hits.removeValue(forKey: url.absoluteString)
        lock.unlock()
    }

    static func hitCount(_ url: URL) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return hits[url.absoluteString] ?? 0
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        lock.lock()
        defer { lock.unlock() }
        return routes[url.absoluteString] != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let route: Route? = {
            Self.lock.lock()
            defer { Self.lock.unlock() }
            Self.hits[url.absoluteString, default: 0] += 1
            return Self.routes[url.absoluteString]
        }()
        guard let route else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let client = self.client
        let requestURL = url
        Task {
            if let hold = route.hold {
                await hold()
            }
            guard let response = HTTPURLResponse(
                url: requestURL,
                statusCode: route.status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            ) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: route.body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}
