import EnglobeDCore
import StremioKit
import SwiftUI

/// An episode in the row: its still with how far it got, its number and name, length and score,
/// and its synopsis. Unreleased episodes show their air date (Home Upcoming style).
struct EpisodeCard: View {
    @Environment(\.cardChrome) private var chrome
    var focusedID: FocusState<String?>.Binding
    let episode: Item
    let action: () -> Void

    private var focused: Bool { focusedID.wrappedValue == episode.id }

    /// Spoiler blur: an episode not started, until it has focus.
    private var hidden: Bool { chrome.blurSpoilers && episode.unstarted && !focused }

    /// Date de sortie si l’épisode n’est pas encore diffusé.
    private var upcomingAirDate: Date? {
        guard !StremioLibraryBridge.isReleased(episode) else { return nil }
        return StremioLibraryBridge.airDate(episode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    RemoteImage(url: ArtURL.poster(episode, height: Int(WideCard.size.height * 2)))
                        .frame(width: WideCard.size.width, height: WideCard.size.height)
                        .blur(radius: hidden ? Theme.px(12) : 0, opaque: true)
                        .animation(Motion.ease(Motion.base), value: hidden)
                    if let progress = episode.userData?.playedPercentage, progress > 0, episode.userData?.played != true {
                        PlaybackProgressBar(progress: progress)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let airs = upcomingAirDate {
                        Text(airs.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(AppLanguage.locale)))
                            .font(Theme.font(Theme.xs, .semibold))
                            .padding(.horizontal, Theme.px(8))
                            .padding(.vertical, Theme.px(3))
                            .background(.black.opacity(0.75), in: Capsule())
                            .padding(Theme.px(8))
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if episode.userData?.played == true {
                        WatchedBadge()
                            .padding(Theme.px(10))
                    }
                }
                .frame(width: WideCard.size.width, height: WideCard.size.height)
                .clipShape(.rect(cornerRadius: Theme.px(12)))
            }
            .buttonStyle(CardStyle(radius: Theme.px(12)))
            .focused(focusedID, equals: episode.id)
            .itemMenu(episode, onPage: true)
            VStack(alignment: .leading, spacing: Theme.px(3)) {
                Text([episode.indexNumber.map { "\($0)." }, episode.name].compactMap { $0 }.joined(separator: " "))
                    .font(Theme.font(Theme.sm, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .blur(radius: hidden ? Theme.px(5) : 0)
                    .animation(Motion.ease(Motion.base), value: hidden)
                HStack(spacing: Theme.px(8)) {
                    if let airs = upcomingAirDate {
                        Text(airs.formatted(.dateTime.day().month(.abbreviated).year().locale(AppLanguage.locale)))
                        Text(untilLabel(airs))
                    } else {
                        if let runtime = episode.runtimeText { Text(runtime) }
                        if let score = episode.communityRating, score > 0 {
                            HStack(spacing: Theme.px(3)) {
                                Image(systemName: "star.fill").foregroundStyle(Theme.star).font(Theme.symbol(10))
                                Text(score, format: .number.precision(.fractionLength(1)))
                            }
                        }
                        if let left = episode.timeLeft { Text(left) }
                    }
                }
                .font(Theme.font(Theme.xs))
                .foregroundStyle(Theme.gray400)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                if let overview = episode.overview, !overview.isEmpty {
                    Text(overview)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(3)
                        .minimumScaleFactor(0.9)
                        .blur(radius: hidden ? Theme.px(5) : 0)
                        .animation(Motion.ease(Motion.base), value: hidden)
                }
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: WideCard.size.width, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
