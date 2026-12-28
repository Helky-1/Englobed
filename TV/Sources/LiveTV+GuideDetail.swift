import IPTVKit
import SwiftUI

struct GuideProgramDetailView: View {
    let detail: GuideProgramSelection
    let onPlay: () -> Void
    let onClose: () -> Void

    @Namespace private var scope
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let entry = detail.entry
            let isLive = entry.isAiring(at: now)
            let synopsis = entry.summary?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let hasSynopsis = !(synopsis ?? "").isEmpty

            ZStack {
                EnglobedTheme.Design.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                        Text(detail.channelName)
                            .font(EnglobedTheme.Design.font(.caption1, .semibold))
                            .foregroundStyle(EnglobedTheme.Design.secondaryText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(alignment: .firstTextBaseline, spacing: EnglobedTheme.Design.space16) {
                            Text(entry.title)
                                .font(EnglobedTheme.Design.font(.title2, .bold))
                                .foregroundStyle(EnglobedTheme.Design.primaryText)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                            if isLive {
                                Text(L("Now"))
                                    .font(EnglobedTheme.Design.font(.caption2, .semibold))
                                    .foregroundStyle(
                                        reduceTransparency
                                            ? EnglobedTheme.Design.primaryText
                                            : EnglobedTheme.Design.live
                                    )
                                    .padding(.horizontal, EnglobedTheme.Design.space16)
                                    .padding(.vertical, EnglobedTheme.Design.space8)
                                    .background(
                                        reduceTransparency
                                            ? EnglobedTheme.Design.opaqueSurface
                                            : EnglobedTheme.Design.live.opacity(0.2),
                                        in: .rect(cornerRadius: EnglobedTheme.Design.badgeRadius)
                                    )
                            }
                        }

                        Text(
                            Self.timeRange.string(from: entry.start)
                                + " – "
                                + Self.timeRange.string(from: entry.end)
                        )
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)

                        RefonteProgressBar(
                            progress: airedShare(from: entry.start, to: entry.end, now: now),
                            height: 7,
                            trackColor: reduceTransparency
                                ? EnglobedTheme.Design.opaqueSurface
                                : EnglobedTheme.Design.progressTrack,
                            fillColor: EnglobedTheme.Design.accent
                        )
                        .frame(maxWidth: 520)
                        .opacity(isLive ? 1 : 0.25)
                    }

                    ScrollView {
                        Text(
                            hasSynopsis
                                ? (synopsis ?? "")
                                : L("No description for this programme.")
                        )
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(
                            hasSynopsis
                                ? EnglobedTheme.Design.secondaryText
                                : EnglobedTheme.Design.tertiaryText
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxHeight: 360)

                    HStack(spacing: EnglobedTheme.Design.space24) {
                        PrimaryPlayButton(accessibilityLabel: L("Play"), action: onPlay)
                            .prefersDefaultFocus(true, in: scope)
                        Button(action: onClose) {
                            Text(L("Back"))
                                .font(EnglobedTheme.Design.font(.body, .semibold))
                                .padding(.horizontal, 36)
                                .padding(.vertical, EnglobedTheme.Design.space16)
                        }
                        .buttonStyle(
                            RefonteCommandButtonStyle(
                                shape: .capsule,
                                appearance: .glass,
                                showsBorder: false
                            )
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
                .frame(maxWidth: 1200, alignment: .leading)
                .focusScope(scope)
            }
        }
    }

    private static let timeRange: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

#if DEBUG
#Preview("Guide — chargement") {
    EPGRowStatusView(state: .loading)
        .padding()
        .frame(width: 400)
        .background(EnglobedTheme.Design.background)
}

#Preview("Guide — sans guide") {
    EPGRowStatusView(state: .unavailable(.noMatch))
        .padding()
        .frame(width: 400)
        .background(EnglobedTheme.Design.background)
}

#Preview("Guide — échec") {
    EPGRowStatusView(state: .unavailable(.downloadFailed(retryInMinutes: 5)), onRetry: {})
        .padding()
        .frame(width: 400)
        .background(EnglobedTheme.Design.background)
}

#Preview("Sans fournisseur") {
    LiveTVEmptyProviderCard(onAdd: {})
        .background(EnglobedTheme.Design.background)
}
#endif
