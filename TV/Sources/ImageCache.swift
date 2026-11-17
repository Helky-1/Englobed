import SwiftUI
import UIKit

/// Same phases as `AsyncImage`, backed by `ImageMemoryCache`.
enum CachedImagePhase {
    case empty
    case success(Image)
    case failure
}

/// Drop-in replacement for `AsyncImage` that keeps decoded bitmaps across remounts.
struct CachedImage<Content: View>: View {
    let url: URL?
    @ViewBuilder let content: (CachedImagePhase) -> Content
    @State private var phase: CachedImagePhase = .empty

    /// Prefer a synchronous memory hit so remounted views never flash the placeholder.
    private var displayPhase: CachedImagePhase {
        if let url, let cached = ImageMemoryCache.image(for: url) {
            return .success(Image(uiImage: cached))
        }
        return phase
    }

    var body: some View {
        content(displayPhase)
            .task(id: url?.absoluteString) {
                guard let url else {
                    phase = .failure
                    return
                }
                if let cached = ImageMemoryCache.image(for: url) {
                    phase = .success(Image(uiImage: cached))
                    return
                }
                phase = .empty
                if let image = await ImageMemoryCache.load(url) {
                    phase = .success(Image(uiImage: image))
                } else {
                    phase = .failure
                }
            }
    }
}

/// In-memory decoded bitmaps for posters / stills. URLSession still hits HTTP cache; this avoids
/// re-decoding and the gray AsyncImage placeholder flash when rows remount.
@MainActor
enum ImageMemoryCache {
    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 250
        cache.totalCostLimit = 80 * 1024 * 1024
        return cache
    }()

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 256 * 1024 * 1024,
            diskPath: "EnglobeD/images"
        )
        config.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: config)
    }()

    static func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    static func store(_ image: UIImage, for url: URL) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        cache.setObject(image, forKey: url as NSURL, cost: cost)
    }

    static func load(_ url: URL) async -> UIImage? {
        if let cached = image(for: url) { return cached }
        do {
            let (data, response) = try await session.data(from: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200
            guard (200..<300).contains(status), let image = UIImage(data: data) else { return nil }
            store(image, for: url)
            return image
        } catch {
            return nil
        }
    }

    /// Prefetch borné (viewport IPTV) — ignore les hits mémoire ; concurrence limitée.
    static func prefetch(_ urls: [URL], maxConcurrent: Int = 4) {
        let pending = urls.filter { image(for: $0) == nil }
        guard !pending.isEmpty else { return }
        let cap = max(1, min(maxConcurrent, pending.count))
        Task { @MainActor in
            await withTaskGroup(of: Void.self) { group in
                for (offset, url) in pending.enumerated() {
                    if offset >= cap {
                        _ = await group.next()
                    }
                    group.addTask { @MainActor in
                        _ = await load(url)
                    }
                }
                await group.waitForAll()
            }
        }
    }

    static func clear() {
        cache.removeAllObjects()
    }
}
