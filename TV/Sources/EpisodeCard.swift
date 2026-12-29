import EnglobeDCore
import StremioKit
import SwiftUI

struct EpisodeCard: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var focusedID: FocusState<String?>.Binding
    let episode: Item
    let action: () -> Void

    private var focused: Bool { focusedID.wrappedValue == episode.id }
    private var hidden: Bool {
        chrome.blurSpoilers && !chrome.lightMode && episode.unstarted && !focused
    }

    private var upcomingAirDate: Date? {
        guard !StremioLibraryBridge.isReleased(episode) else { return nil }
        return StremioLibraryBridge.airDate(episode)
    }

    private var progress: Double? {
        guard let value = episode.userData?.playedPercentage, value > 0, episode.userData?.played != true else {
            return nil
        }
        return value / 100
    }

    private var subtitle: String {
        var parts: [String] = []
        if let airs = upcomingAirDate {
            parts.append(airs.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLanguage.locale)))
            parts.append(untilLabel(airs))
        } else {
            if let runtime = episode.runtimeText { parts.append(runtime) }
            if let score = episode.communityRating, score > 0 {
                parts.append(String(format: "★ %.1f", score))
            }
            if let left = episode.timeLeft { parts.append(left) }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let progressValue = progress
        MediaCard(
            title: [episode.indexNumber.map { "\($0)." }, episode.name].compactMap { $0 }.joined(separator: " "),
            subtitle: subtitle,
            footnote: episode.overview,
            systemImage: "play.rectangle",
            artworkURL: ArtURL.still(episode, height: Int(WideCard.size.height * 2)),
            shape: .video169,
            width: EnglobedDesign.videoCardSize.width,
            progress: progressValue,
            progressAccessibilityLabel: progressValue.map { "\(Int(($0 * 100).rounded())) %" },
            topLeadingBadgeText: upcomingAirDate.map {
                $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(AppLanguage.locale))
            },
            showsWatchedBadge: episode.userData?.played == true,
            titleLineLimit: 1,
            footnoteOnFocusOnly: true,
            action: action
        )
        .focused(focusedID, equals: episode.id)
        .itemMenu(episode, onPage: true)
        .blur(radius: hidden ? 12 : 0, opaque: true)
        .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: hidden)
        .accessibilityElement(children: .combine)
    }
}
