import ImageIO
import SwiftUI
import UIKit

/// Same phases as `AsyncImage`, backed by `ImageMemoryCache`.
enum CachedImagePhase {
    case empty
    case success(Image)
    case failure
}

/// Drop-in replacement for `AsyncImage` that keeps decoded bitmaps across remounts.
/// Prefetch wake-up : notification **par URL** (pas de bus `revision` global).
struct CachedImage<Content: View>: View {
    let url: URL?
    /// Taille d’affichage en points ; `nil` → plafond TV par défaut.
    var targetSize: CGSize? = nil
    @ViewBuilder let content: (CachedImagePhase) -> Content

    @State private var phase: CachedImagePhase = .empty
    @State private var fadeIn = false
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Hit mémoire synchrone pour éviter le flash au remount ; sinon `phase`.
    private var displayPhase: CachedImagePhase {
        if let url, let cached = ImageMemoryCache.image(for: url) {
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
            .animation(Motion.ease(reduceMotion ? Motion.fast : Motion.base), value: fadeIn)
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
                await load()
            }
            .onReceive(ImageMemoryCache.didStore) { note in
                guard let ready = note.object as? URL, ready == url else { return }
                guard let cached = ImageMemoryCache.image(for: ready) else { return }
                applySuccess(cached, animated: phase.isEmpty)
            }
    }

    /// Présence cache pour l’URL courante — distinct du fondu réseau (`fadeIn`).
    private var memoryHitKey: String {
        guard let url, ImageMemoryCache.image(for: url) != nil else { return "miss" }
        return "hit:\(url.absoluteString)"
    }

    private var taskKey: String {
        "\(url?.absoluteString ?? "")|\(Int(maxPixelSize))"
    }

    private var hasMemoryHit: Bool {
        guard let url else { return false }
        return ImageMemoryCache.image(for: url) != nil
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
        if let cached = ImageMemoryCache.image(for: url) {
            applySuccess(cached, animated: false)
            return
        }
        fadeIn = false
        phase = .empty
        if let image = await ImageMemoryCache.load(url, maxPixelSize: maxPixelSize) {
            guard !Task.isCancelled else { return }
            applySuccess(image, animated: true)
        } else if let cached = ImageMemoryCache.image(for: url) {
            applySuccess(cached, animated: true)
        } else {
            phase = .failure
        }
    }

    @MainActor
    private func applySuccess(_ image: UIImage, animated: Bool) {
        phase = .success(Image(uiImage: image))
        if animated {
            if !fadeIn { fadeIn = true }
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
/// Network + ImageIO downsample run off the main actor; only cache publish hops to MainActor.
enum ImageMemoryCache {
    /// Plafond pixels (grand côté) pour les prefetch / appels sans taille de vue.
    static let defaultMaxPixelSize: CGFloat = 960

    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 250
        cache.totalCostLimit = 80 * 1024 * 1024
        return cache
    }()

    private static let urlCache = URLCache(
        memoryCapacity: 32 * 1024 * 1024,
        diskCapacity: 256 * 1024 * 1024,
        diskPath: "EnglobeD/images"
    )

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: config)
    }()

    private static let inflightLock = NSLock()
    private static var inflight: [NSURL: Task<UIImage?, Never>] = [:]

    /// Émis après un `store` — les vues filtrent sur leur URL (pas de revision globale).
    static var didStore: NotificationCenter.Publisher {
        NotificationCenter.default.publisher(for: .englobeDImageMemoryCached)
    }

    /// NSCache is thread-safe; safe to read from any actor for sync SwiftUI hits.
    static func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    static func maxPixelSize(for targetSize: CGSize?, scale: CGFloat) -> CGFloat {
        let scale = max(scale, 1)
        guard let targetSize else { return defaultMaxPixelSize }
        let points = max(targetSize.width, targetSize.height)
        guard points > 0 else { return defaultMaxPixelSize }
        return min(max(points * scale, 64), defaultMaxPixelSize)
    }

    @MainActor
    static func store(_ image: UIImage, for url: URL) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        cache.setObject(image, forKey: url as NSURL, cost: cost)
        NotificationCenter.default.post(name: .englobeDImageMemoryCached, object: url)
    }

    static func load(_ url: URL, maxPixelSize: CGFloat = defaultMaxPixelSize) async -> UIImage? {
        if let cached = image(for: url) { return cached }
        let key = url as NSURL
        let task: Task<UIImage?, Never> = {
            inflightLock.lock()
            defer { inflightLock.unlock() }
            if let existing = inflight[key] { return existing }
            let created = Task.detached(priority: .userInitiated) {
                await fetchAndDecode(url, maxPixelSize: maxPixelSize)
            }
            inflight[key] = created
            return created
        }()
        let decoded = await task.value
        inflightLock.lock()
        inflight.removeValue(forKey: key)
        inflightLock.unlock()
        guard let decoded else { return nil }
        if let raced = image(for: url) { return raced }
        await store(decoded, for: url)
        return decoded
    }

    /// Prefetch borné (viewport IPTV) — ignore les hits mémoire ; concurrence limitée.
    /// Decode reste hors MainActor via `load`.
    static func prefetch(_ urls: [URL], maxConcurrent: Int = 4, maxPixelSize: CGFloat = defaultMaxPixelSize) {
        let pending = urls.filter { image(for: $0) == nil }
        guard !pending.isEmpty else { return }
        let cap = max(1, min(maxConcurrent, pending.count))
        Task {
            await withTaskGroup(of: Void.self) { group in
                for (offset, url) in pending.enumerated() {
                    if offset >= cap {
                        _ = await group.next()
                    }
                    group.addTask {
                        _ = await load(url, maxPixelSize: maxPixelSize)
                    }
                }
                await group.waitForAll()
            }
        }
    }

    @MainActor
    static func clear() {
        cache.removeAllObjects()
        urlCache.removeAllCachedResponses()
        inflightLock.lock()
        for (_, task) in inflight { task.cancel() }
        inflight.removeAll()
        inflightLock.unlock()
    }

    private static func fetchAndDecode(_ url: URL, maxPixelSize: CGFloat) async -> UIImage? {
        do {
            let (data, response) = try await session.data(from: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200
            guard (200..<300).contains(status) else { return nil }
            return downsample(data: data, maxPixelSize: maxPixelSize)
        } catch {
            return nil
        }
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

extension Notification.Name {
    fileprivate static let englobeDImageMemoryCached = Notification.Name("EnglobeD.imageMemoryCached")
}
