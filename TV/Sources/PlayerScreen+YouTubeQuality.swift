import SwiftUI
import YouTubeKit

extension PlayerChrome {
    @ViewBuilder var youtubeQualityButton: some View {
        if model.request.isYouTubePlayback, !model.youtubeQualityOptions.isEmpty {
            Button { open(.quality) } label: {
                Text(model.youtubeQualityShortLabel)
            }
            .buttonStyle(SoftPillStyle())
            .focused($focus, equals: .quality)
            .padding(.leading, Theme.px(8))
            .accessibilityLabel(Text(L("Quality")))
        }
    }
}

extension PlayerPanelView {
    @ViewBuilder var youtubeQualityGroup: some View {
        group(L("Quality")) {
            row(L("Auto"), on: model.request.youtubeMaximumHeight == nil) {
                chooseYouTubeQuality(maximumHeight: nil)
            }
            ForEach(model.youtubeQualityOptions) { quality in
                row(
                    model.youtubeQualityLabel(quality),
                    detail: youtubeQualityDetail(quality),
                    on: model.request.youtubeMaximumHeight != nil
                        && model.request.youtubeSelectedQualityID == quality.id
                ) {
                    chooseYouTubeQuality(maximumHeight: quality.height)
                }
            }
            Text(model.youtubeQualitySelectionDetail)
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .padding(.horizontal, Theme.px(12))
                .focusable()
        }
    }

    func chooseYouTubeQuality(maximumHeight: Int?) {
        Task { await model.selectYouTubeQuality(maximumHeight: maximumHeight) }
        done()
    }

    func youtubeQualityDetail(_ quality: YouTubeQualityOption) -> String? {
        guard let bitrate = quality.bitrate, bitrate > 0 else { return nil }
        return MediaFormat.mbps(Double(bitrate) / 1_000_000)
    }
}
