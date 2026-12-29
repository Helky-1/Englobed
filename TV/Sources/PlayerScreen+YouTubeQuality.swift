import SwiftUI
import YouTubeKit

extension PlayerChrome {
    @ViewBuilder var youtubeQualityButton: some View {
        if model.request.isYouTubePlayback, !model.youtubeQualityOptions.isEmpty {
            PlayerCircleTextButton(
                text: model.youtubeQualityShortLabel,
                label: L("Quality"),
                focus: $focus,
                focusValue: .quality,
                action: { open(.quality) }
            )
        }
    }
}

extension PlayerPanelView {
    @ViewBuilder var youtubeQualityGroup: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            row(
                L("Auto"),
                on: model.request.youtubeMaximumHeight == nil,
                focusID: "quality:auto"
            ) {
                chooseYouTubeQuality(maximumHeight: nil)
            }
            ForEach(model.youtubeQualityOptions) { quality in
                row(
                    model.youtubeQualityLabel(quality),
                    detail: youtubeQualityDetail(quality),
                    on: model.request.youtubeMaximumHeight != nil
                        && model.request.youtubeSelectedQualityID == quality.id,
                    focusID: "quality:\(quality.id)"
                ) {
                    chooseYouTubeQuality(maximumHeight: quality.height)
                }
            }
            panelMessage(model.youtubeQualitySelectionDetail)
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
