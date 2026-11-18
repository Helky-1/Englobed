import SwiftUI
import UIKit

/// Same phases as `AsyncImage`, backed by `ImageMemoryCache`.
enum CachedImagePhase {
    case empty
    case success(Image)
    case failure
}

/// Notifie les `CachedImage` visibles quand le prefetch remplit le cache sans leur `.task`.
@MainActor
final class ImageMemoryCacheBus: ObservableObject {
    static let shared = ImageMemoryCacheBus()
    @Published private(set) var revision: UInt64 = 0
    private var coalesceScheduled = false

    /// Coalescé sur le prochain tour de run loop — évite N republish pendant un prefetch.
    func noteStore() {
        guard !coalesceScheduled else { return }
        coalesceScheduled = true
        Task { @MainActor in
            coalesceScheduled = false
            revision &+= 1
        }
    }
}

/// Drop-in replacement for `AsyncImage` that keeps decoded bitmaps across remounts.
struct CachedImage<Content: View>: View {
    let url: URL?
    @ViewBuilder let content: (CachedImagePhase) -> Content
    @State private var phase: CachedImagePhase = .empty
    @State private var fadeIn = false
    @ObservedObject private var cacheBus = ImageMemoryCacheBus.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Prefer a synchronous memory hit so remounted views never flash the placeholder.
    /// `cacheBus.revision` force un re-read après prefetch (sinon phase reste `.empty`).
    private var displayPhase: CachedImagePhase {
        _ = cacheBus.revision
        if let url, let cached = ImageMemoryCache.image(for: url) {
            return .success(Image(uiImage: cached))
        }
        return phase
    }

    var body: some View {
        content(displayPhase)
            .opacity(fadeOpacity)
            .animation(Motion.ease(reduceMotion ? Motion.fast : Motion.base), value: fadeIn)
            .onChange(of: displayPhaseKey) { _, key in
                // Hit mémoire : visible tout de suite ; chargement réseau : fondu une fois.
                if key.hasPrefix("ok:") {
                    if !fadeIn { fadeIn = true }
                } else {
                    fadeIn = false
                }
            }
            .task(id: url?.absoluteString) {
                fadeIn = false
                guard let url else {
                    phase = .failure
                    return
                }
                if let cached = ImageMemoryCache.image(for: url) {
                    phase = .success(Image(uiImage: cached))
                    fadeIn = true
                    return
                }
                phase = .empty
                if let image = await ImageMemoryCache.load(url) {
                    guard !Task.isCancelled else { return }
                    phase = .success(Image(uiImage: image))
                    fadeIn = true
                } else if let cached = ImageMemoryCache.image(for: url) {
                    // Prefetch a pu gagner la course pendant l’échec / annulation.
                    phase = .success(Image(uiImage: cached))
                    fadeIn = true
                } else {
                    phase = .failure
                }
            }
    }

    private var fadeOpacity: Double {
        switch displayPhase {
        case .success: return fadeIn ? 1 : 0
        default: return 1
        }
    }

    private var displayPhaseKey: String {
        switch displayPhase {
        case .empty: return "empty"
        case .failure: return "fail"
        case .success: return "ok:\(url?.absoluteString ?? "")"
        }
    }
}

/// In-memory decoded bitmaps for posters / stills. URLSession still hits HTTP cache; this avoids
/// re-decoding and the gray AsyncImage placeholder flash when rows remount.
/// Network + `UIImage(data:)` run off the main actor; only cache publish hops to MainActor.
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

    /// NSCache is thread-safe; safe to read from any actor for sync SwiftUI hits.
    static func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    @MainActor
    static func store(_ image: UIImage, for url: URL) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        cache.setObject(image, forKey: url as NSURL, cost: cost)
        ImageMemoryCacheBus.shared.noteStore()
    }

    static func load(_ url: URL) async -> UIImage? {
        if let cached = image(for: url) { return cached }
        let decoded: UIImage? = await Task.detached(priority: .userInitiated) {
            do {
                let (data, response) = try await session.data(from: url)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                guard (200..<300).contains(status) else { return nil }
                return UIImage(data: data)
            } catch {
                return nil
            }
        }.value
        guard let decoded else { return nil }
        if let raced = image(for: url) { return raced }
        await store(decoded, for: url)
        return decoded
    }

    /// Prefetch borné (viewport IPTV) — ignore les hits mémoire ; concurrence limitée.
    /// Decode reste hors MainActor via `load`.
    static func prefetch(_ urls: [URL], maxConcurrent: Int = 4) {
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
                        _ = await load(url)
                    }
                }
                await group.waitForAll()
            }
        }
    }

    @MainActor
    static func clear() {
        cache.removeAllObjects()
    }
}
