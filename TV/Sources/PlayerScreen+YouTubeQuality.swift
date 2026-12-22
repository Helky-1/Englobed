import SwiftUI
import YouTubeKit

extension PlayerChrome {
    @ViewBuilder var youtubeQualityButton: some View {
        if model.request.isYouTubePlayback, !model.youtubeQualityFormats.isEmpty {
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
            row(L("Auto"), on: model.request.youtubeItag == nil) {
                chooseYouTubeQuality(itag: nil)
            }
            ForEach(model.youtubeQualityFormats) { format in
                row(
                    model.youtubeQualityLabel(format),
                    detail: youtubeQualityDetail(format),
                    on: model.request.youtubeItag == format.itag
                ) {
                    chooseYouTubeQuality(itag: format.itag)
                }
            }
        }
    }

    func chooseYouTubeQuality(itag: Int?) {
        Task { await model.selectYouTubeQuality(itag: itag) }
        done()
    }

    func youtubeQualityDetail(_ format: YouTubeProgressiveFormat) -> String? {
        guard let bitrate = format.bitrate, bitrate > 0 else { return nil }
        return MediaFormat.mbps(Double(bitrate) / 1_000_000)
    }
}
