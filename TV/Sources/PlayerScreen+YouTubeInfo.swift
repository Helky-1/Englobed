import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubePlayerInfoPanel: View {
    @Bindable var model: PlayerModel
    let play: (Item) -> Void

    @State private var details: YouTubeVideoDetails?
    @State private var detailsPhase: YouTubeLoadPhase = .idle
    @State private var detailsReloadToken = 0

    private var videoID: YouTubeVideoID? {
        model.request.resolvedYouTubeVideoID
    }

    private var displayDetails: YouTubeVideoDetails? {
        guard let videoID, let details, details.videoID == videoID else { return nil }
        return details
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            Text(model.request.item.displayTitle)
                .font(Theme.font(Theme.xl, .bold))
                .lineLimit(3)
            if detailsPhase == .loading, displayDetails == nil {
                ProgressView()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if case .failed(let message) = detailsPhase {
                YouTubeInlineErrorView(message: message, onRetry: retryDetails)
            }
            if let description = displayDetails?.description, !description.isEmpty {
                YouTubeDescriptionView(description: description)
            }
            if !model.youTubeUpNext.isEmpty {
                Text(L("Up next"))
                    .font(Theme.font(Theme.lg, .semibold))
                ForEach(model.youTubeUpNext) { item in
                    Button {
                        play(item)
                    } label: {
                        VStack(alignment: .leading, spacing: Theme.px(4)) {
                            Text(item.displayTitle)
                                .font(Theme.font(Theme.base, .medium))
                                .lineLimit(2)
                            if let channel = item.overview, !channel.isEmpty {
                                Text(channel)
                                    .font(Theme.font(Theme.sm))
                                    .foregroundStyle(Theme.gray400)
                                    .lineLimit(1)
                            }
                            if let duration = durationText(for: item) {
                                Text(duration)
                                    .font(Theme.font(Theme.xs, .medium))
                                    .foregroundStyle(Theme.gray400)
                                    .monospacedDigit()
                            }
                        }
                        .padding(.horizontal, Theme.px(12))
                        .padding(.vertical, Theme.px(8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(PanelRowStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
