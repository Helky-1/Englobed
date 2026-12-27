import Foundation
import Observation
import YouTubeKit

@Observable
@MainActor
final class YouTubeRelatedHistoryStore {
    private(set) var videos: [YouTubeUpNextItem] = []
    private(set) var phase: YouTubeLoadPhase = .idle

    private let client: YouTubeUpNextClient
    private var generation = 0
    private var loadedSourceID: YouTubeVideoID?
    private var loadingSourceID: YouTubeVideoID?

    init(
        client: YouTubeUpNextClient = YouTubeUpNextClient(
            localeProvider: appYouTubeInnerTubeLocaleProvider
        )
    ) {
        self.client = client
    }

    func load(for historyIDs: [YouTubeVideoID], force: Bool = false) async {
        guard let sourceID = YouTubeRelatedHistoryPolicy.sourceID(in: historyIDs) else {
            generation += 1
            loadedSourceID = nil
            loadingSourceID = nil
            videos = []
            phase = .idle
            return
        }
        if loadingSourceID == sourceID { return }
        if !force, loadedSourceID == sourceID { return }

        if loadedSourceID != sourceID {
            loadedSourceID = nil
            videos = []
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

        do {
            let fetched = try await client.upNext(
                videoID: sourceID,
                limit: YouTubeRelatedHistoryPolicy.limit
            )
            guard generation == currentGeneration, !Task.isCancelled else { return }
            videos = YouTubeRelatedHistoryPolicy.items(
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
            videos = []
            phase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }
}
