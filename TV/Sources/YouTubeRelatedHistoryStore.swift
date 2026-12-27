import Foundation
import Observation
import YouTubeKit
import YouTubeMusicKit

@Observable
@MainActor
final class YouTubeRelatedHistoryStore {
    private var rawVideos: [YouTubeUpNextItem] = []
    private(set) var phase: YouTubeLoadPhase = .idle

    private let client: YouTubeUpNextClient
    private let center: YouTubeLocalDataCenter
    private var generation = 0
    private var loadedSourceID: YouTubeVideoID?
    private var loadingSourceID: YouTubeVideoID?

    var videos: [YouTubeUpNextItem] {
        YouTubeLocalContentFilterPolicy.visible(rawVideos, filters: center.contentFilters)
    }

    init(
        client: YouTubeUpNextClient = YouTubeUpNextClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider
        ),
        center: YouTubeLocalDataCenter = .shared
    ) {
        self.client = client
        self.center = center
    }

    func load(for historyIDs: [YouTubeVideoID], force: Bool = false) async {
        guard let sourceID = YouTubeRelatedHistoryPolicy.sourceID(in: historyIDs) else {
            generation += 1
            loadedSourceID = nil
            loadingSourceID = nil
            rawVideos = []
            phase = .idle
            return
        }
        if loadingSourceID == sourceID { return }
        if !force, loadedSourceID == sourceID { return }

        if loadedSourceID != sourceID {
            loadedSourceID = nil
            rawVideos = []
        }
        generation += 1
        let currentGeneration = generation
        loadingSourceID = sourceID
        phase = .loading
        defer {
            if generation == currentGeneration {
                loadingSourceID = nil
            }
        }

        await center.load()
        guard generation == currentGeneration, !Task.isCancelled else { return }
        do {
            let fetched = try await client.upNext(
                videoID: sourceID,
                limit: YouTubeRelatedHistoryPolicy.limit
            )
            guard generation == currentGeneration, !Task.isCancelled else { return }
            rawVideos = YouTubeRelatedHistoryPolicy.items(
                from: fetched,
                excluding: sourceID
            )
            loadedSourceID = sourceID
            phase = .loaded
        } catch is CancellationError {
            guard generation == currentGeneration else { return }
            phase = loadedSourceID == sourceID ? .loaded : .idle
        } catch let error as YouTubeError where error == .cancelled {
            guard generation == currentGeneration else { return }
            phase = loadedSourceID == sourceID ? .loaded : .idle
        } catch {
            guard generation == currentGeneration, !Task.isCancelled else { return }
            rawVideos = []
            phase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }
}
