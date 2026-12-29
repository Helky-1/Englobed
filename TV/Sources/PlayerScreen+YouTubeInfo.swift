import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubePlayerInfoPanel: View {
    @Bindable var model: PlayerModel
    let play: (Item) -> Void
    let focus: FocusState<String?>.Binding

    @State private var details: YouTubeVideoDetails?
    @State private var detailsPhase: YouTubeLoadPhase = .idle
    @State private var detailsReloadToken = 0

    private static let thumbnailSize = CGSize(width: 192, height: 108)

    private var videoID: YouTubeVideoID? {
        model.request.resolvedYouTubeVideoID
    }

    private var displayDetails: YouTubeVideoDetails? {
        guard let videoID, let details, details.videoID == videoID else { return nil }
        return details
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            Text(model.request.item.displayTitle)
                .font(EnglobedTheme.Design.font(.headline, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .focusable()
                .focused(focus, equals: "info:title")
            if detailsPhase == .loading, displayDetails == nil {
                EnglobedSkeletonView(style: .row)
            }
            if case .failed(let message) = detailsPhase {
                YouTubeInlineErrorView(
                    message: message,
                    onRetry: retryDetails,
                    presentation: .roadmap
                )
            }
            if let description = displayDetails?.description, !description.isEmpty {
                YouTubeDescriptionView(description: description)
            }
            if !model.visibleYouTubeUpNext.isEmpty {
                Text(L("Up next"))
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                ForEach(model.visibleYouTubeUpNext) { item in
                    ListRow(
                        title: item.displayTitle,
                        subtitle: item.overview,
                        metadata: durationText(for: item),
                        artworkURL: ArtURL.poster(item),
                        artworkSize: Self.thumbnailSize,
                        artworkFallbackSystemImage: "play.rectangle",
                        showsChevron: true,
                        action: { play(item) }
                    )
                    .focused(focus, equals: "info:\(item.id)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.youTubePresentationMode, .roadmap)
        .task(id: "\(model.request.id)-info-\(detailsReloadToken)") {
            await loadDetails()
        }
    }

    private func durationText(for item: Item) -> String? {
        guard let ticks = item.runTimeTicks, ticks > 0 else { return nil }
        return PlayButtonInfoBuilder.clock(Double(ticks) / 10_000)
    }

    private func retryDetails() {
        detailsReloadToken &+= 1
    }

    private func loadDetails() async {
        detailsPhase = .loading
        guard let videoID else {
            detailsPhase = .loaded
            return
        }
        do {
            let fetched = try await YouTubeDetails.fetch(videoID: videoID)
            guard !Task.isCancelled else { return }
            details = fetched
            detailsPhase = .loaded
        } catch is CancellationError {
            return
        } catch let error as YouTubeError where error == .cancelled {
            return
        } catch {
            guard !Task.isCancelled else { return }
            detailsPhase = .failed(YouTubeDiscoveryErrorMessage.text(for: error))
        }
    }
}
