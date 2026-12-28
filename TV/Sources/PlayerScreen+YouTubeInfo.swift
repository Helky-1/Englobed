import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubePlayerInfoPanel: View {
    @Bindable var model: PlayerModel
    let play: (Item) -> Void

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
        VStack(alignment: .leading, spacing: MediaTheme.cardSpacing) {
            Text(model.request.item.displayTitle)
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
                .lineLimit(3)
            if detailsPhase == .loading, displayDetails == nil {
                MediaLoadingView(kind: .videoRow)
            }
            if case .failed(let message) = detailsPhase {
                YouTubeInlineErrorView(message: message, onRetry: retryDetails)
            }
            if let description = displayDetails?.description, !description.isEmpty {
                YouTubeDescriptionView(description: description)
            }
            if !model.visibleYouTubeUpNext.isEmpty {
                Text(L("Up next"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                ForEach(model.visibleYouTubeUpNext) { item in
                    Button {
                        play(item)
                    } label: {
                        HStack(spacing: MediaTheme.contentSpacing) {
                            CachedImage(
                                url: ArtURL.poster(item),
                                targetSize: Self.thumbnailSize
                            ) { phase in
                                if case .success(let image) = phase {
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                } else {
                                    ZStack {
                                        MediaTheme.surfaceElevated
                                        Image(systemName: "play.rectangle")
                                            .font(MediaTheme.mediaSymbol(32))
                                            .foregroundStyle(MediaTheme.textTertiary)
                                    }
                                }
                            }
                            .frame(
                                width: Self.thumbnailSize.width,
                                height: Self.thumbnailSize.height
                            )
                            .clipShape(.rect(cornerRadius: MediaTheme.badgeCornerRadius))
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                                Text(item.displayTitle)
                                    .font(MediaTheme.font(.body, .medium))
                                    .foregroundStyle(MediaTheme.textPrimary)
                                    .lineLimit(2)
                                if let channel = item.overview, !channel.isEmpty {
                                    Text(channel)
                                        .font(MediaTheme.font(.metadata))
                                        .foregroundStyle(MediaTheme.textTertiary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if let duration = durationText(for: item) {
                                Text(duration)
                                    .font(MediaTheme.font(.metadata, .medium))
                                    .foregroundStyle(MediaTheme.textTertiary)
                                    .monospacedDigit()
                                    .frame(minWidth: 64, alignment: .trailing)
                            }
                            Image(systemName: "play.fill")
                                .font(MediaTheme.mediaSymbol(20))
                                .foregroundStyle(MediaTheme.textTertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, MediaTheme.contentSpacing)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
                    }
                    .buttonStyle(MediaRowStyle())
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
