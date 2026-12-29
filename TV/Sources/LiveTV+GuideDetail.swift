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
                EnglobedDesign.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                    VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                        Text(detail.channelName)
                            .font(EnglobedDesign.font(.caption1, .semibold))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(alignment: .firstTextBaseline, spacing: EnglobedDesign.space16) {
                            Text(entry.title)
                                .font(EnglobedDesign.font(.title2, .bold))
                                .foregroundStyle(EnglobedDesign.primaryText)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                            if isLive {
                                Text(L("Now"))
                                    .font(EnglobedDesign.font(.caption2, .semibold))
                                    .foregroundStyle(
                                        reduceTransparency
                                            ? EnglobedDesign.primaryText
                                            : EnglobedDesign.live
                                    )
                                    .padding(.horizontal, EnglobedDesign.space16)
                                    .padding(.vertical, EnglobedDesign.space8)
                                    .background(
                                        reduceTransparency
                                            ? EnglobedDesign.opaqueSurface
                                            : EnglobedDesign.live.opacity(0.2),
                                        in: .rect(cornerRadius: EnglobedDesign.badgeRadius)
                                    )
                            }
                        }

                        Text(
                            Self.timeRange.string(from: entry.start)
                                + " – "
                                + Self.timeRange.string(from: entry.end)
                        )
                        .font(EnglobedDesign.font(.body))
                        .foregroundStyle(EnglobedDesign.secondaryText)

                        RefonteProgressBar(
                            progress: airedShare(from: entry.start, to: entry.end, now: now),
                            height: 7,
                            trackColor: reduceTransparency
                                ? EnglobedDesign.opaqueSurface
                                : EnglobedDesign.progressTrack,
                            fillColor: EnglobedDesign.accent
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
                        .font(EnglobedDesign.font(.body))
                        .foregroundStyle(
                            hasSynopsis
                                ? EnglobedDesign.secondaryText
                                : EnglobedDesign.tertiaryText
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxHeight: 360)

                    HStack(spacing: EnglobedDesign.space24) {
                        PrimaryPlayButton(label: L("Play"), accessibilityLabel: L("Play"), action: onPlay)
                            .prefersDefaultFocus(true, in: scope)
                        Button(action: onClose) {
                            Text(L("Back"))
                                .font(EnglobedDesign.font(.body, .semibold))
                                .padding(.horizontal, 36)
                                .padding(.vertical, EnglobedDesign.space16)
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
        .background(EnglobedDesign.background)
}

#Preview("Guide — sans guide") {
    EPGRowStatusView(state: .unavailable(.noMatch))
        .padding()
        .frame(width: 400)
        .background(EnglobedDesign.background)
}

#Preview("Guide — échec") {
    EPGRowStatusView(state: .unavailable(.downloadFailed(retryInMinutes: 5)), onRetry: {})
        .padding()
        .frame(width: 400)
        .background(EnglobedDesign.background)
}

#Preview("Sans fournisseur") {
    LiveTVEmptyProviderCard(onAdd: {})
        .background(EnglobedDesign.background)
}
#endif
