import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class YouTubeSubscriptionsFeedStore {
    private var rawVideos: [YouTubeUpNextItem] = []
    private(set) var phase: YouTubeLoadPhase = .idle
    private(set) var partialError: String?

    private let client: YouTubeDiscoveryClient
    private let center: YouTubeLocalDataCenter
    private var loadedSubscriptionIDs: [String]?
    private var loadingSubscriptionIDs: [String]?
    private var loadGeneration = 0

    var videos: [YouTubeUpNextItem] {
        YouTubeLocalContentFilterPolicy.visible(rawVideos, filters: center.contentFilters)
    }

    init(
        client: YouTubeDiscoveryClient = YouTubeDiscoveryClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider,
            popularTitle: L("Popular")
        ),
        center: YouTubeLocalDataCenter = .shared
    ) {
        self.client = client
        self.center = center
    }

    func load(force: Bool = false) async {
        let subscriptions = YouTubeLocalContentFilterPolicy.visible(
            channels: center.subscriptions,
            filters: center.contentFilters
        )
        let identifiers = subscriptions.map(\.id)
        if loadingSubscriptionIDs == identifiers { return }
        if !force, loadingSubscriptionIDs == nil, loadedSubscriptionIDs == identifiers { return }
        let previousPhase = phase
        let previousPartialError = partialError
        loadGeneration += 1
        let generation = loadGeneration
        loadingSubscriptionIDs = identifiers
        defer {
            if generation == loadGeneration {
                loadingSubscriptionIDs = nil
                if Task.isCancelled {
                    if case .loading = previousPhase {
                        phase = loadedSubscriptionIDs == identifiers ? .loaded : .idle
                    } else {
                        phase = previousPhase
                        partialError = previousPartialError
                    }
                }
            }
        }
        if subscriptions.isEmpty {
            rawVideos = []
            partialError = nil
            loadedSubscriptionIDs = identifiers
            phase = .loaded
            return
        }

        phase = .loading
        partialError = nil
        var results: [YouTubeSubscriptionFeedResult] = []
        let batchSize = 6
        for start in stride(from: 0, to: subscriptions.count, by: batchSize) {
            let end = min(start + batchSize, subscriptions.count)
            let batch = Array(subscriptions[start..<end])
            let batchResults = await withTaskGroup(
                of: YouTubeSubscriptionFeedResult.self,
                returning: [YouTubeSubscriptionFeedResult].self
            ) { group in
                var collected: [YouTubeSubscriptionFeedResult] = []
                for (offset, subscription) in batch.enumerated() {
                    let index = start + offset
                    group.addTask { [client] in
                        do {
                            let page = try await client.collection(
                                browseID: subscription.channelID.rawValue,
                                title: subscription.title,
                                thumbnailURL: subscription.thumbnailURL,
                                limit: 5
                            )
                            return YouTubeSubscriptionFeedResult(
                                index: index,
                                videos: page.videos,
                                failed: false
                            )
                        } catch {
                            return YouTubeSubscriptionFeedResult(index: index, videos: [], failed: true)
                        }
                    }
                }
                for await result in group {
                    collected.append(result)
                }
                return collected
            }
            results.append(contentsOf: batchResults)
            guard !Task.isCancelled, generation == loadGeneration else { return }
        }

        let currentIdentifiers = YouTubeLocalContentFilterPolicy.visible(
            channels: center.subscriptions,
            filters: center.contentFilters
        ).map(\.id)
        guard generation == loadGeneration, currentIdentifiers == identifiers else { return }
        let failedCount = results.count(where: { $0.failed })
        var seen: Set<YouTubeVideoID> = []
        rawVideos = results.sorted { $0.index < $1.index }.flatMap(\.videos).filter { video in
            seen.insert(video.videoID).inserted
        }
        loadedSubscriptionIDs = identifiers
        if failedCount > 0 {
            partialError = L("Some followed channels couldn't load. Your local subscriptions are unchanged.")
        }
        if rawVideos.isEmpty, failedCount > 0 {
            phase = .failed(L("Couldn't load new videos from your channels."))
        } else {
            phase = .loaded
        }
    }
}
