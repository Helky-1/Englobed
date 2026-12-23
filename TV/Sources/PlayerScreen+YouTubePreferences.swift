import SwiftUI
import YouTubeKit
import YouTubeMusicKit

extension PlayerChrome {
    @ViewBuilder var youtubeChannelButton: some View {
        if let collection = model.youtubeChannelCollection {
            Button(L("Open channel %@", collection.title)) {
                openYouTubeChannel(collection)
            }
            .buttonStyle(SoftPillStyle())
            .focused($focus, equals: .channel)
            .accessibilityLabel(Text(L("Open channel %@", collection.title)))
        }
    }

    @ViewBuilder var youtubePlaybackRateButton: some View {
        if (model.isYouTubeAdvancedPlayback || model.request.isMusicPlayback), !model.isLive {
            Button { open(.speed) } label: {
                Text(model.youTubePlaybackRateLabel)
            }
            .buttonStyle(SoftPillStyle())
            .focused($focus, equals: .speed)
            .padding(.leading, Theme.px(8))
            .accessibilityLabel(Text(L("Playback speed")))
            .accessibilityValue(Text(model.youTubePlaybackRateLabel))
        }
    }
}

extension PlayerModel {
    var youTubeAutomaticTrackLabel: String {
        L("Automatic")
    }

    var youTubeAudioSelectionUnavailableMessage: String {
        L("Audio track selection is unavailable for this playback route.")
    }

    var youTubePlaybackRateLabel: String {
        L("%@×", speed.formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale)))
    }
}

extension PlayerPanelView {
    func chooseYouTubePlaybackRate(_ rate: Double) {
        model.selectYouTubePlaybackRate(rate)
        done()
    }

    func youTubePlaybackRateLabel(_ rate: Double) -> String {
        L("%@×", rate.formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale)))
    }
}
