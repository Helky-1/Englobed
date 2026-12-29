import Foundation
import IPTVKit
import UIKit

final class InflightSlot {
    var task: Task<UIImage?, Never>?
    var waiterCount = 0
    var finished = false
}

final class LeaveToken {
    let slot: InflightSlot
    var left = false
    init(slot: InflightSlot) { self.slot = slot }
}

/// Au plus 4 téléchargements simultanés par hôte. Le créneau est transféré au waiter suivant.
actor ImageHostGate {
    private var inFlight: [String: Int] = [:]
    private var waiters: [String: [Waiter]] = [:]

    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, Error>
    }

    func acquire(host: String) async throws {
        let key = host.isEmpty ? "_" : host
        if ImageFetchPolicy.canStartHostFetch(inFlight: inFlight[key] ?? 0) {
            inFlight[key, default: 0] += 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                waiters[key, default: []].append(Waiter(id: id, continuation: continuation))
            }
        } onCancel: {
            Task { await self.cancelWait(host: key, id: id) }
        }
    }

    func release(host: String) {
        let key = host.isEmpty ? "_" : host
        if var queue = waiters[key], !queue.isEmpty {
            let next = queue.removeFirst()
            waiters[key] = queue
            next.continuation.resume()
            return
        }
        inFlight[key] = max(0, (inFlight[key] ?? 1) - 1)
    }

    private func cancelWait(host: String, id: UUID) {
        guard var queue = waiters[host], let index = queue.firstIndex(where: { $0.id == id }) else { return }
        let waiter = queue.remove(at: index)
        waiters[host] = queue
        waiter.continuation.resume(throwing: CancellationError())
    }
}

/// URLCache images : les entrées de plus de 7 jours sont ignorées.
final class ExpiringImageURLCache: URLCache {

    override func storeCachedResponse(_ cachedResponse: CachedURLResponse, for request: URLRequest) {
        super.storeCachedResponse(Self.stamp(cachedResponse) ?? cachedResponse, for: request)
    }

    override func cachedResponse(for request: URLRequest) -> CachedURLResponse? {
        guard let cached = super.cachedResponse(for: request) else { return nil }
        if Self.isExpired(cached) {
            removeCachedResponse(for: request)
            return nil
        }
        return cached
    }

    private static func stamp(_ cached: CachedURLResponse) -> CachedURLResponse? {
        guard let http = cached.response as? HTTPURLResponse else { return nil }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            headers["\(key)"] = "\(value)"
        }
        headers[ImageFetchPolicy.storedAtHeader] = String(Date().timeIntervalSince1970)
        let url = http.url ?? cached.response.url
        guard let url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: http.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: headers
              ) else { return nil }
        return CachedURLResponse(
            response: response,
            data: cached.data,
            userInfo: cached.userInfo,
            storagePolicy: cached.storagePolicy
        )
    }

    private static func isExpired(_ cached: CachedURLResponse, now: Date = Date()) -> Bool {
        guard let http = cached.response as? HTTPURLResponse else { return true }
        let raw = http.value(forHTTPHeaderField: ImageFetchPolicy.storedAtHeader)
        guard let storedAt = ImageFetchPolicy.storedAt(fromHeader: raw) else { return true }
        return ImageFetchPolicy.diskEntryIsExpired(storedAt: storedAt, now: now)
    }
}
