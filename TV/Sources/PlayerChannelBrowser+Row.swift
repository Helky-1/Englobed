import EnglobeDCore
import IPTVKit
import SwiftUI

// MARK: - Rangée

struct BrowserChannelRow: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let channelId: String
    let number: Int
    let isPlaying: Bool
    let onPlay: () -> Void

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("HHmm")
        return formatter
    }()

    var body: some View {
        // `epg.revision` invalide logo / nom ; horaires live → `TimelineView` dans le bloc EPG.
        let _ = epg.revision
        let channel = IPTVStore.shared.channel(id: channelId)

        Button(action: onPlay) {
            // `isFocused` lu dans le label (descendant du bouton focusable).
            BrowserChannelRowLabel(
                channelId: channelId,
                number: number,
                isPlaying: isPlaying,
                channelName: channel?.name ?? "",
                item: channel?.asItem(),
                timeFormatter: Self.timeFormatter
            )
        }
        .buttonStyle(BrowserRowStyle(selected: isPlaying))
        // Textes EPG (TimelineView) + nom : VoiceOver combine sans recalcul `nowAndNext` ici.
        .accessibilityElement(children: .combine)
    }
}

private struct BrowserChannelRowLabel: View {
    @Environment(\.isFocused) private var focused
    let channelId: String
    let number: Int
    let isPlaying: Bool
    let channelName: String
    let item: Item?
    let timeFormatter: DateFormatter

    private static let logoSize = CGSize(width: Theme.px(96), height: Theme.px(54))

    var body: some View {
        HStack(spacing: Theme.px(14)) {
            Text("\(number)")
                .font(Theme.mono(Theme.xs, weight: .medium))
                .foregroundStyle(Theme.gray400)
                .frame(width: Theme.px(44), alignment: .trailing)

            ZStack {
                if let item {
                    ChannelLogo(channel: item, targetSize: Self.logoSize)
                } else {
                    RoundedRectangle(cornerRadius: Theme.px(6))
                        .fill(Theme.gray800)
                }
            }
            .frame(width: Self.logoSize.width, height: Self.logoSize.height)

            VStack(alignment: .leading, spacing: Theme.px(4)) {
                HStack(spacing: Theme.px(8)) {
                    Text(channelName)
                        .font(Theme.font(Theme.lg, .semibold))
                        .lineLimit(1)
                    if isPlaying {
                        HStack(spacing: Theme.px(6)) {
                            Circle()
                                .fill(Color.red)
                                .frame(width: Theme.px(8), height: Theme.px(8))
                            Text(L("LIVE"))
                                .font(Theme.font(Theme.xs, .semibold))
                                .foregroundStyle(Theme.gray300)
                        }
                    }
                }
                BrowserChannelEPG(
                    channelId: channelId,
                    showNext: focused,
                    timeFormatter: timeFormatter
                )
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.px(12))
        .padding(.vertical, Theme.px(10))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - EPG rangée

private struct BrowserChannelEPG: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let channelId: String
    let showNext: Bool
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
            RoundedRectangle(cornerRadius: Theme.px(4))
                .fill(Theme.gray800)
                .frame(height: Theme.px(14))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(1)
        case .unavailable(.downloadFailed(let minutes)):
            Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                .font(Theme.font(Theme.sm))
                .foregroundStyle(Theme.gray400)
                .lineLimit(1)
        case .loaded:
            BrowserChannelProgrammeBlock(
                channelId: channelId,
                showNext: showNext,
                timeFormatter: timeFormatter
            )
        }
    }
}

/// Horaire + barre — `TimelineView` isolé, une mise à jour à la minute.
private struct BrowserChannelProgrammeBlock: View {
    let channelId: String
    let showNext: Bool
    let timeFormatter: DateFormatter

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

            VStack(alignment: .leading, spacing: Theme.px(4)) {
                Text(title)
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(1)

                if let programme {
                    Text(L(
                        "%@–%@ · %ld min left",
                        timeFormatter.string(from: programme.start),
                        timeFormatter.string(from: programme.end),
                        minutes
                    ))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(1)

                    PlaybackProgressBar(
                        progress: fraction * 100,
                        height: Theme.px(3),
                        capsule: true
                    )
                }

                // Hauteur réservée : pas de saut de liste au focus.
                Text(liveNext ?? " ")
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(1)
                    .opacity(showNext && liveNext != nil ? 1 : 0)
                    .accessibilityHidden(!(showNext && liveNext != nil))
            }
        }
    }
}

/// Rangée focusable — contour discret au focus, teinte si sélectionnée hors focus.
struct BrowserRowStyle: ButtonStyle {
    var selected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        Inner(label: configuration.label, selected: selected)
    }

    private struct Inner<Label: View>: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let selected: Bool

        var body: some View {
            label
                .foregroundStyle(Color.white)
                .background {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .fill(focused ? Color.white.opacity(0.10) : (selected ? Color.white.opacity(0.12) : Color.clear))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .strokeBorder(
                            focused ? Color.white.opacity(0.9) : Color.clear,
                            lineWidth: 2
                        )
                }
                .scaleEffect(focused && !reduceMotion ? 1.02 : 1)
                .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
        }
    }
}
