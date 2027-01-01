import EnglobeDCore
import IPTVKit
import SwiftUI

struct ZapBannerLayout: View {
    let content: ZapBannerSnapshot
    let phase: ZapPhase
    let now: Date

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let statusKey = ZapPhaseLabel.text(for: phase)
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.55), .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 520)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
                if let statusKey {
                    ZapStatusPill(title: L(statusKey))
                        .accessibilityHidden(true)
                }
                bannerCard(status: statusKey.map { L($0) })
            }
            .padding(.horizontal, ZapBannerMetrics.marginH)
            .padding(.bottom, ZapBannerMetrics.marginBottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            if content.previous != nil || content.next != nil {
                VStack(spacing: EnglobedDesign.space16) {
                    if let previous = content.previous {
                        ZapNeighborCard(neighbor: previous, upcoming: false)
                    }
                    if let next = content.next {
                        ZapNeighborCard(neighbor: next, upcoming: true)
                    }
                }
                .padding(.trailing, ZapBannerMetrics.marginH)
                .padding(.bottom, ZapBannerMetrics.neighborBottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .focusable(false)
    }

    private func bannerCard(status: String?) -> some View {
        HStack(alignment: .center, spacing: ZapBannerMetrics.columnGap) {
            numberColumn
            logoTile(content.logo, size: ZapBannerMetrics.logo, radius: ZapBannerMetrics.logoRadius)
            textColumn
        }
        .padding(.horizontal, ZapBannerMetrics.padH)
        .padding(.vertical, ZapBannerMetrics.padV)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.clear.englobedGlass(
                shape: RoundedRectangle(
                    cornerRadius: ZapBannerMetrics.bannerRadius,
                    style: .continuous
                )
            )
        }
        .glassEffectTransition(.materialize)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(status: status))
    }

    private var numberColumn: some View {
        VStack(spacing: EnglobedDesign.space8) {
            Text(L("CH"))
                .font(EnglobedDesign.font(.caption1, .bold))
                .tracking(2.4)
                .foregroundStyle(EnglobedDesign.accent)
            Text(content.number ?? "")
                .font(EnglobedDesign.font(.title1, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .monospacedDigit()
        }
        .frame(width: ZapBannerMetrics.numberWidth)
    }

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            HStack(alignment: .center, spacing: EnglobedDesign.space16) {
                Text(content.name)
                    .font(EnglobedDesign.font(.headline, .semibold))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(content.badges, id: \.self) { badge in
                    Text(badge)
                        .font(EnglobedDesign.font(.caption2, .semibold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .padding(.vertical, EnglobedDesign.space8)
                        .background(
                            reduceTransparency
                                ? EnglobedDesign.opaqueSurface
                                : Color.white.opacity(0.14),
                            in: Capsule()
                        )
                }
            }
            if content.hasGuide, let title = content.nowTitle {
                Text(title)
                    .font(EnglobedDesign.font(.title2, .bold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                if let start = content.nowStart, let end = content.nowEnd {
                    progressLine(start: start, end: end)
                }
                if let nextTitle = content.nextTitle, !nextTitle.isEmpty {
                    nextLine(title: nextTitle, start: content.nextStart)
                }
            } else {
                Text(L("Guide unavailable"))
                    .font(EnglobedDesign.font(.title2))
                    .italic()
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func progressLine(start: Date, end: Date) -> some View {
        let fraction = ZapBannerFormat.fraction(start: start, end: end, now: now)
        let remaining = ZapBannerFormat.remainingMinutes(end: end, now: now)
        return HStack(spacing: EnglobedDesign.space16) {
            Text(ZapBannerFormat.clock(start))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .monospacedDigit()
            ZapTrack(fraction: fraction)
            Text(ZapBannerFormat.clock(end))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .monospacedDigit()
            Text(L("%ld min remaining", remaining))
                .font(EnglobedDesign.font(.caption1, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .monospacedDigit()
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: ZapBannerMetrics.remainingWidth, alignment: .trailing)
        }
    }

    private func nextLine(title: String, start: Date?) -> some View {
        HStack(spacing: EnglobedDesign.space16) {
            Text(L("UP NEXT"))
                .font(EnglobedDesign.font(.caption2, .bold))
                .tracking(2.4)
                .foregroundStyle(EnglobedDesign.accent)
            Text(nextDetail(title: title, start: start))
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func nextDetail(title: String, start: Date?) -> String {
        guard let start else { return title }
        return "\(ZapBannerFormat.clock(start)) · \(title)"
    }

    private func accessibilityText(status: String?) -> String {
        let remaining: Int?
        if let end = content.nowEnd, content.hasGuide {
            remaining = ZapBannerFormat.remainingMinutes(end: end, now: now)
        } else {
            remaining = nil
        }
        let spoken: String?
        if content.hasGuide, let start = content.nextStart, content.nextTitle != nil {
            spoken = ZapBannerFormat.spokenClock(start)
        } else {
            spoken = nil
        }
        let nowTitle = content.hasGuide ? content.nowTitle : L("Guide unavailable")
        return ZapBannerFormat.accessibilityLabel(
            number: content.number,
            name: content.name,
            nowTitle: nowTitle,
            remainingMinutes: remaining,
            nextTitle: content.hasGuide ? content.nextTitle : nil,
            nextSpokenTime: spoken,
            status: status
        )
    }

    private func logoTile(_ item: Item, size: CGSize, radius: CGFloat) -> some View {
        ChannelLogo(channel: item, targetSize: size)
            .frame(width: size.width, height: size.height)
            .clipShape(.rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .stroke(EnglobedDesign.border, lineWidth: 1)
            }
    }
}

struct ZapTrack: View {
    var fraction: Double
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        RefonteProgressBar(
            progress: fraction,
            height: ZapBannerMetrics.trackHeight,
            trackColor: reduceTransparency
                ? EnglobedDesign.opaqueSurface
                : EnglobedDesign.progressTrack,
            fillColor: EnglobedDesign.accent
        )
        .frame(maxWidth: .infinity)
    }
}

struct ZapStatusPill: View {
    let title: String
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(EnglobedDesign.accent)
                .frame(width: 14, height: 14)
            Text(title)
                .font(EnglobedDesign.font(.caption1, .semibold))
                .foregroundStyle(
                    reduceTransparency ? EnglobedDesign.primaryText : EnglobedDesign.accent
                )
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, EnglobedDesign.space16)
        .padding(.vertical, EnglobedDesign.space8)
        .background(
            reduceTransparency
                ? EnglobedDesign.opaqueSurface
                : EnglobedDesign.accent.opacity(0.18),
            in: Capsule()
        )
        .overlay { Capsule().stroke(EnglobedDesign.accent, lineWidth: 1) }
    }
}

struct ZapNeighborCard: View {
    let neighbor: ZapNeighborSnapshot
    let upcoming: Bool

    var body: some View {
        HStack(spacing: EnglobedDesign.space16) {
            Image(systemName: upcoming ? "chevron.down" : "chevron.up")
                .font(EnglobedDesign.icon(30, .semibold))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .frame(width: 32)
            if let number = neighbor.number {
                Text(number)
                    .font(EnglobedDesign.font(.body, .bold))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .monospacedDigit()
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 72, alignment: .leading)
            }
            ChannelLogo(channel: neighbor.logo, targetSize: ZapBannerMetrics.neighborLogo)
                .frame(
                    width: ZapBannerMetrics.neighborLogo.width,
                    height: ZapBannerMetrics.neighborLogo.height
                )
                .clipShape(.rect(cornerRadius: EnglobedDesign.badgeRadius))
            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                Text(neighbor.name)
                    .font(EnglobedDesign.font(.body, .semibold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let program = neighbor.program, !program.isEmpty {
                    Text(program)
                        .font(EnglobedDesign.font(.caption2))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, EnglobedDesign.space16)
        .padding(.vertical, EnglobedDesign.space16)
        .frame(width: ZapBannerMetrics.neighborWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ZapBannerMetrics.neighborRadius, style: .continuous)
                .fill(EnglobedDesign.opaqueSurface)
        )
        .overlay {
            RoundedRectangle(cornerRadius: ZapBannerMetrics.neighborRadius)
                .stroke(EnglobedDesign.border, lineWidth: 1)
        }
    }
}
