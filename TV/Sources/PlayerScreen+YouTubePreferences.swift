import SwiftUI
import YouTubeKit
import YouTubeMusicKit

extension PlayerChrome {
    @ViewBuilder var youtubeChannelButton: some View {
        if let collection = model.youtubeChannelCollection {
            playerPill(
                L("Open channel %@", collection.title),
                focusValue: .channel,
                action: { openYouTubeChannel(collection) }
            )
        }
    }

    @ViewBuilder var youtubePlaybackRateButton: some View {
        if (model.isYouTubeAdvancedPlayback || model.request.isMusicPlayback), !model.isLive {
            PlayerCircleTextButton(
                text: model.youTubePlaybackRateLabel,
                label: L("Playback speed"),
                focus: $focus,
                focusValue: .speed,
                action: { open(.speed) }
            )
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
