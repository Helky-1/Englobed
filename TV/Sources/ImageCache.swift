import ImageIO
import IPTVKit
import SwiftUI
import UIKit

/// Same phases as `AsyncImage`, backed by `ImageMemoryCache`.
enum CachedImagePhase {
    case empty
    case success(Image)
    case failure
}

/// Drop-in replacement for `AsyncImage` that keeps decoded bitmaps across remounts.
/// Réveil : la vue attend le chargement de sa clé (URL + palier), pas une notification globale.
struct CachedImage<Content: View>: View {
    let url: URL?
    /// Taille d’affichage en points ; `nil` → plafond TV par défaut.
    var targetSize: CGSize? = nil
    @ViewBuilder let content: (CachedImagePhase) -> Content

    @State private var phase: CachedImagePhase = .empty
    @State private var fadeIn = false
    /// Instantané du démarrage réseau — fondu seulement si l’image arrive après 100 ms.
    @State private var loadStartedAt: Date?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isShellPlaceActive) private var placeActive

    /// Hit mémoire synchrone pour éviter le flash au remount ; sinon `phase`.
    private var displayPhase: CachedImagePhase {
        if let url, let cached = ImageMemoryCache.image(for: url, maxPixelSize: maxPixelSize) {
            return .success(Image(uiImage: cached))
        }
        return phase
    }

    private var maxPixelSize: CGFloat {
        ImageMemoryCache.maxPixelSize(for: targetSize, scale: displayScale)
    }

    var body: some View {
        content(displayPhase)
            .opacity(fadeOpacity)
            .animation(
                Motion.ease(reduceMotion ? Motion.fast : 0.15),
                value: fadeIn
            )
            // Hit mémoire synchrone (remount / prefetch) : visible tout de suite, sans attendre `.task`.
            // `onChange` ne tire pas sur la valeur initiale — sync explicite à l’apparition.
            .onAppear { syncMemoryFade() }
            .onChange(of: memoryHitKey) { _, key in
                if key.hasPrefix("hit:") {
                    if !fadeIn { fadeIn = true }
                } else {
                    fadeIn = false
                }
            }
            .task(id: taskKey) {
                guard placeActive else { return }
                await load()
            }
    }

    /// Présence cache pour l’URL et le palier courants — distinct du fondu réseau (`fadeIn`).
    private var memoryHitKey: String {
        guard let url, ImageMemoryCache.image(for: url, maxPixelSize: maxPixelSize) != nil else { return "miss" }
        return "hit:\(ImageFetchPolicy.cacheKey(url: url, maxPixelSize: maxPixelSize))"
    }

    private var taskKey: String {
        let key = url.map { ImageFetchPolicy.cacheKey(url: $0, maxPixelSize: maxPixelSize) } ?? ""
        return "\(key)|\(placeActive)"
    }

    private var hasMemoryHit: Bool {
        guard let url else { return false }
        return ImageMemoryCache.image(for: url, maxPixelSize: maxPixelSize) != nil
    }

    private var fadeOpacity: Double {
        switch displayPhase {
        case .success:
            // LazyVGrid remount : bitmap déjà en NSCache → opaque dès la 1ʳᵉ frame
            // (sinon `fadeIn == false` laisse une tuile vide jusqu’au `.task`).
            return (fadeIn || hasMemoryHit) ? 1 : 0
        default:
            return 1
        }
    }

    private func syncMemoryFade() {
        if hasMemoryHit, !fadeIn { fadeIn = true }
    }

    @MainActor
    private func load() async {
        guard let url else {
            fadeIn = false
            phase = .failure
            return
        }
        // Hit mémoire : ne pas forcer `fadeIn = false` (évite un frame transparent en grille).
        if let cached = ImageMemoryCache.image(for: url, maxPixelSize: maxPixelSize) {
            applySuccess(cached, animated: false)
            return
        }
        fadeIn = false
        phase = .empty
        loadStartedAt = Date()
        let image = await ImageMemoryCache.load(url, maxPixelSize: maxPixelSize)
        guard !Task.isCancelled else { return }
        let elapsed = loadStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        // Fondu 150 ms seulement si l’image arrive après 100 ms (évite flash cache chaud).
        let shouldFade = !reduceMotion && elapsed >= 0.1
        if let image {
            applySuccess(image, animated: shouldFade)
        } else if let cached = ImageMemoryCache.image(for: url, maxPixelSize: maxPixelSize) {
            applySuccess(cached, animated: shouldFade)
        } else {
            phase = .failure
        }
    }

    @MainActor
    private func applySuccess(_ image: UIImage, animated: Bool) {
        phase = .success(Image(uiImage: image))
        if animated {
            fadeIn = false
            withAnimation(Motion.ease(0.15)) { fadeIn = true }
        } else {
            fadeIn = true
        }
    }
}

private extension CachedImagePhase {
    var isEmpty: Bool {
        if case .empty = self { return true }
        return false
    }
}

/// In-memory decoded bitmaps for posters / stills. URLSession still hits HTTP cache; this avoids
/// re-decoding and the gray AsyncImage placeholder flash when rows remount.
/// Clé = URL + palier. Un seul téléchargement par clé ; annulé quand le dernier waiter part.
enum ImageMemoryCache {
    /// Plafond pixels (grand côté) avant arrondi au palier, pour les appels sans taille de vue.
    /// 512 par défaut ; 256 en mode Allégé (`PerformanceProfile` ↔ `ImageFetchPolicy.pixelTiers`).
    /// Ne vide pas le cache.
    static var defaultMaxPixelSize: CGFloat {
        CGFloat(PerformanceRuntime.profile.imageMaxPixel)
    }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 250
        cache.totalCostLimit = 80 * 1024 * 1024
        return cache
    }()

    private static let urlCache = ExpiringImageURLCache(
        memoryCapacity: 32 * 1024 * 1024,
        diskCapacity: 256 * 1024 * 1024,
        diskPath: "EnglobeD/images"
    )

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = ImageFetchPolicy.requestTimeout
        config.httpMaximumConnectionsPerHost = ImageFetchPolicy.maxConcurrentPerHost
        return URLSession(configuration: config)
    }()

    private static let inflightLock = NSLock()
    private static var slots: [String: InflightSlot] = [:]
    private static var negativeUntil: [String: Date] = [:]
    private static let hostGate = ImageHostGate()

    /// NSCache is thread-safe; safe to read from any actor for sync SwiftUI hits.
    static func image(for url: URL, maxPixelSize: CGFloat = defaultMaxPixelSize) -> UIImage? {
        let key = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: maxPixelSize) as NSString
        return cache.object(forKey: key)
    }

    static func maxPixelSize(for targetSize: CGSize?, scale: CGFloat) -> CGFloat {
        let scale = max(scale, 1)
        let raw: CGFloat
        if let targetSize {
            let points = max(targetSize.width, targetSize.height)
            raw = points > 0 ? min(points * scale, defaultMaxPixelSize) : defaultMaxPixelSize
        } else {
            raw = defaultMaxPixelSize
        }
        return CGFloat(ImageFetchPolicy.pixelTier(forMaxPixelSize: raw))
    }

    static func store(_ image: UIImage, for url: URL, maxPixelSize: CGFloat = defaultMaxPixelSize) {
        let key = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: maxPixelSize) as NSString
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        cache.setObject(image, forKey: key, cost: cost)
    }

    /// Attend le résultat partagé de cette clé. Annulé avec la tâche appelante (vue disparue).
    static func load(_ url: URL, maxPixelSize: CGFloat = defaultMaxPixelSize) async -> UIImage? {
        let key = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: maxPixelSize)
        if let cached = cache.object(forKey: key as NSString) { return cached }
        if isNegative(key) { return nil }

        let slot = join(key: key, url: url, maxPixelSize: maxPixelSize)
        guard let task = slot.task else { return nil }
        let token = LeaveToken(slot: slot)
        let image: UIImage? = await withTaskCancellationHandler {
            let value = await task.value
            leaveOnce(token, key: key, cancel: false)
            return value ?? cache.object(forKey: key as NSString)
        } onCancel: {
            leaveOnce(token, key: key, cancel: true)
        }
        return image
    }

    private static func leaveOnce(_ token: LeaveToken, key: String, cancel: Bool) {
        inflightLock.lock()
        let alreadyLeft = token.left
        if !alreadyLeft { token.left = true }
        inflightLock.unlock()
        guard !alreadyLeft else { return }
        leave(slot: token.slot, key: key, cancel: cancel)
    }

    /// Prefetch borné (viewport IPTV). Structuré : l’annulation du parent coupe les téléchargements.
    static func prefetch(
        _ urls: [URL],
        maxConcurrent: Int = 4,
        maxPixelSize: CGFloat = defaultMaxPixelSize
    ) async {
        let pending = urls.filter { url in
            let key = ImageFetchPolicy.cacheKey(url: url, maxPixelSize: maxPixelSize)
            return image(for: url, maxPixelSize: maxPixelSize) == nil && !isNegative(key)
        }
        guard !pending.isEmpty else { return }
        let cap = max(1, min(maxConcurrent, pending.count))
        await withTaskGroup(of: Void.self) { group in
            for url in pending.prefix(cap) {
                group.addTask {
                    _ = await load(url, maxPixelSize: maxPixelSize)
                }
            }
            for url in pending.dropFirst(cap) {
                if Task.isCancelled { break }
                _ = await group.next()
                if Task.isCancelled { break }
                group.addTask {
                    _ = await load(url, maxPixelSize: maxPixelSize)
                }
            }
            if Task.isCancelled {
                group.cancelAll()
            }
        }
    }

    @MainActor
    static func clear() {
        cache.removeAllObjects()
        urlCache.removeAllCachedResponses()
        inflightLock.lock()
        let running = slots
        slots.removeAll()
        negativeUntil.removeAll()
        for slot in running.values {
            slot.finished = true
            slot.task?.cancel()
        }
        inflightLock.unlock()
    }

    /// Un `Task` par clé. Les appelants sont les waiters : le dernier qui part annule le réseau.
    private static func join(key: String, url: URL, maxPixelSize: CGFloat) -> InflightSlot {
        inflightLock.lock()
        defer { inflightLock.unlock() }
        if let existing = slots[key], !existing.finished {
            existing.waiterCount = ImageFetchPolicy.waiterCountAfterJoin(existing: existing.waiterCount)
            return existing
        }
        let created = InflightSlot()
        created.waiterCount = ImageFetchPolicy.waiterCountAfterJoin(existing: nil)
        let pixels = CGFloat(ImageFetchPolicy.pixelTier(forMaxPixelSize: maxPixelSize))
        created.task = Task {
            await runFetch(url: url, key: key, maxPixelSize: pixels, slot: created)
        }
        slots[key] = created
        return created
    }

    private static func runFetch(url: URL, key: String, maxPixelSize: CGFloat, slot: InflightSlot) async -> UIImage? {
        let image = await fetchAndDecode(url, cacheKey: key, maxPixelSize: maxPixelSize)
        inflightLock.lock()
        let abandoned = slot.finished
        inflightLock.unlock()
        guard let image, !abandoned, !Task.isCancelled else { return nil }
        store(image, for: url, maxPixelSize: maxPixelSize)
        return image
    }

    /// Départ d’un waiter. `cancel` : la vue a disparu — couper le réseau s’il ne reste personne.
    private static func leave(slot: InflightSlot, key: String, cancel: Bool) {
        inflightLock.lock()
        defer { inflightLock.unlock() }
        guard let stillWaiting = ImageFetchPolicy.waiterCountAfterLeave(existing: slot.waiterCount) else {
            slot.waiterCount = 0
            slot.finished = true
            if slots[key] === slot {
                slots.removeValue(forKey: key)
            }
            if cancel {
                slot.task?.cancel()
            }
            return
        }
        slot.waiterCount = stillWaiting
    }

    private static func isNegative(_ key: String, now: Date = Date()) -> Bool {
        inflightLock.lock()
        defer { inflightLock.unlock() }
        guard let expiry = negativeUntil[key] else { return false }
        if ImageFetchPolicy.isNegativeCacheHit(expiry: expiry, now: now) { return true }
        negativeUntil.removeValue(forKey: key)
        return false
    }

    private static func noteNegative(_ key: String, now: Date = Date()) {
        inflightLock.lock()
        negativeUntil[key] = ImageFetchPolicy.negativeExpiry(from: now)
        inflightLock.unlock()
    }

    private static func fetchAndDecode(_ url: URL, cacheKey: String, maxPixelSize: CGFloat) async -> UIImage? {
        let host = url.host ?? ""
        do {
            try await hostGate.acquire(host: host)
        } catch {
            return nil
        }
        do {
            let image = try await download(url, cacheKey: cacheKey, maxPixelSize: maxPixelSize)
            await hostGate.release(host: host)
            return image
        } catch is CancellationError {
            await hostGate.release(host: host)
            return nil
        } catch let error as URLError where error.code == .cancelled {
            await hostGate.release(host: host)
            return nil
        } catch {
            await hostGate.release(host: host)
            if !Task.isCancelled {
                noteNegative(cacheKey)
            }
            return nil
        }
    }

    private static func download(_ url: URL, cacheKey: String, maxPixelSize: CGFloat) async throws -> UIImage? {
        try Task.checkCancellation()
        var request = URLRequest(url: url, timeoutInterval: ImageFetchPolicy.requestTimeout)
        request.cachePolicy = .returnCacheDataElseLoad
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else {
            noteNegative(cacheKey)
            return nil
        }
        guard let image = downsample(data: data, maxPixelSize: maxPixelSize) else {
            noteNegative(cacheKey)
            return nil
        }
        return image
    }

    /// ImageIO thumbnail — évite de décoder le bitmap pleine résolution en mémoire.
    private static func downsample(data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return UIImage(data: data)
        }
        let pixelCap = max(maxPixelSize, 64)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelCap,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return UIImage(cgImage: cgImage)
        }
        return UIImage(data: data)
    }
}

private final class InflightSlot {
    var task: Task<UIImage?, Never>?
    var waiterCount = 0
    var finished = false
}

private final class LeaveToken {
    let slot: InflightSlot
    var left = false
    init(slot: InflightSlot) { self.slot = slot }
}

/// Au plus 4 téléchargements simultanés par hôte. Le créneau est transféré au waiter suivant.
private actor ImageHostGate {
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
private final class ExpiringImageURLCache: URLCache {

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
