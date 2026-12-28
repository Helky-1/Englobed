import EnglobeDCore
import IPTVKit
import SwiftUI

struct BrowserChannelRow: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let channelId: String
    let number: Int
    let isPlaying: Bool
    let onPlay: () -> Void

    static let logoSize = CGSize(width: 160, height: 90)

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("HHmm")
        return formatter
    }()

    var body: some View {
        let _ = epg.revision
        let channel = IPTVStore.shared.channel(id: channelId)
        let item = channel?.asItem()

        ListRow(
            title: channel?.name ?? "",
            isSelected: isPlaying,
            artworkURL: item.flatMap { ChannelArtwork.url(for: $0) },
            artworkSize: Self.logoSize,
            artworkFallbackSystemImage: "tv",
            artworkContentMode: .fit,
            artworkImagePadding: EnglobedTheme.Design.space16,
            leadingText: "\(number)",
            subtitleContent: AnyView(
                BrowserChannelEPG(
                    channelId: channelId,
                    timeFormatter: Self.timeFormatter
                )
            ),
            action: onPlay
        )
        .accessibilityElement(children: .combine)
    }
}

private struct BrowserChannelEPG: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    @Environment(\.isFocused) private var focused
    let channelId: String
    let timeFormatter: DateFormatter

    var body: some View {
        let _ = epg.revision
        let state = IPTVStore.shared.epgRowState(
            for: channelId,
            minProgrammes: 1,
            isPrefetching: false
        )
        switch state {
        case .loading:
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.badgeRadius)
                .fill(EnglobedTheme.Design.opaqueSurface)
                .frame(height: 25)
                .accessibilityLabel(L("Chargement du guide"))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(EnglobedTheme.Design.font(.caption2))
                .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        case .unavailable(.downloadFailed(let minutes)):
            Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                .font(EnglobedTheme.Design.font(.caption2))
                .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        case .loaded:
            BrowserChannelProgrammeBlock(
                channelId: channelId,
                showNext: focused,
                timeFormatter: timeFormatter
            )
        }
    }
}

private struct BrowserChannelProgrammeBlock: View {
    let channelId: String
    let showNext: Bool
    let timeFormatter: DateFormatter

    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let pair = IPTVStore.shared.nowAndNext(for: channelId, at: now)
            let programme = pair.now
            let title = programme?.title ?? L("Live")
            let liveNext = pair.next?.title
            let fraction = programme.map {
                ProgrammeProgress.fraction(start: $0.start, end: $0.end, now: now)
            } ?? 0
            let minutes = programme.map {
                ProgrammeProgress.minutesLeft(end: $0.end, now: now)
            } ?? 0

            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                Text(title)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if let programme {
                    Text(L(
                        "%@–%@ · %ld min left",
                        timeFormatter.string(from: programme.start),
                        timeFormatter.string(from: programme.end),
                        minutes
                    ))
                    .font(EnglobedTheme.Design.font(.caption2))
                    .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                    RefonteProgressBar(
                        progress: fraction,
                        height: 7,
                        trackColor: focused
                            ? EnglobedTheme.Design.ink.opacity(0.25)
                            : (reduceTransparency
                                ? EnglobedTheme.Design.opaqueSurface
                                : EnglobedTheme.Design.progressTrack),
                        fillColor: focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.accent
                    )
                    .frame(maxWidth: .infinity)
                }

                Text(liveNext ?? " ")
                    .font(EnglobedTheme.Design.font(.caption2))
                    .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(showNext && liveNext != nil ? 1 : 0)
                    .accessibilityHidden(!(showNext && liveNext != nil))
            }
        }
    }
}
