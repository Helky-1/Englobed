import EnglobeDCore
import IPTVKit
import SwiftUI

struct ZapBannerLayout: View {
    let content: ZapBannerSnapshot
    let phase: ZapPhase
    let now: Date

    var body: some View {
        let statusKey = ZapPhaseLabel.text(for: phase)
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.55), .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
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
                VStack(spacing: 12) {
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
        .background(Theme.background.opacity(0.88), in: .rect(cornerRadius: ZapBannerMetrics.bannerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: ZapBannerMetrics.bannerRadius)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(status: status))
    }

    private var numberColumn: some View {
        VStack(spacing: 0) {
            Text(L("CH"))
                .font(Theme.font(ZapBannerMetrics.css(24), .bold))
                .tracking(2.4)
                .foregroundStyle(Theme.brand500)
            Text(content.number ?? "")
                .font(Theme.font(ZapBannerMetrics.css(112), .extrabold))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.35)
                .lineLimit(1)
                .monospacedDigit()
        }
        .frame(width: ZapBannerMetrics.numberWidth)
    }

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text(content.name)
                    .font(Theme.font(ZapBannerMetrics.css(30), .semibold))
                    .foregroundStyle(Theme.gray200)
                    .lineLimit(1)
                ForEach(content.badges, id: \.self) { badge in
                    Text(badge)
                        .font(Theme.font(ZapBannerMetrics.css(24), .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
            }
            if content.hasGuide, let title = content.nowTitle {
                Text(title)
                    .font(Theme.font(ZapBannerMetrics.css(56), .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                if let start = content.nowStart, let end = content.nowEnd {
                    progressLine(start: start, end: end)
                }
                if let nextTitle = content.nextTitle, !nextTitle.isEmpty {
                    nextLine(title: nextTitle, start: content.nextStart)
                }
            } else {
                Text(L("Guide indisponible"))
                    .font(Theme.font(ZapBannerMetrics.css(56)))
                    .italic()
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func progressLine(start: Date, end: Date) -> some View {
        let fraction = ZapBannerFormat.fraction(start: start, end: end, now: now)
        let remaining = ZapBannerFormat.remainingMinutes(end: end, now: now)
        return HStack(spacing: 14) {
            Text(ZapBannerFormat.clock(start))
                .font(Theme.font(ZapBannerMetrics.css(26)))
                .foregroundStyle(Theme.gray300)
                .monospacedDigit()
            ZapTrack(fraction: fraction)
            Text(ZapBannerFormat.clock(end))
                .font(Theme.font(ZapBannerMetrics.css(26)))
                .foregroundStyle(Theme.gray300)
                .monospacedDigit()
            Text(L("Reste %ld min", remaining))
                .font(Theme.font(ZapBannerMetrics.css(26), .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: ZapBannerMetrics.remainingWidth, alignment: .trailing)
        }
    }

    private func nextLine(title: String, start: Date?) -> some View {
        HStack(spacing: 14) {
            Text(L("À SUIVRE"))
                .font(Theme.font(ZapBannerMetrics.css(24), .bold))
                .tracking(2.4)
                .foregroundStyle(Theme.brand500)
            Text(nextDetail(title: title, start: start))
                .font(Theme.font(ZapBannerMetrics.css(30)))
                .foregroundStyle(Theme.gray200)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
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
        let nowTitle = content.hasGuide ? content.nowTitle : L("Guide indisponible")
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
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            }
    }
}

struct ZapTrack: View {
    var fraction: Double

    var body: some View {
        Capsule()
            .fill(Color.white.opacity(0.16))
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Theme.brand500)
                    .scaleEffect(x: CGFloat(min(max(fraction, 0), 1)), anchor: .leading)
            }
            .clipShape(Capsule())
            .frame(maxWidth: .infinity)
            .frame(height: ZapBannerMetrics.trackHeight)
    }
}

struct ZapStatusPill: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.brand500)
                .frame(width: 14, height: 14)
            Text(title)
                .font(Theme.font(ZapBannerMetrics.css(28), .semibold))
                .foregroundStyle(Theme.brand500)
                .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(Theme.brand500.opacity(0.18), in: Capsule())
        .overlay { Capsule().stroke(Theme.brand500, lineWidth: 2) }
    }
}

struct ZapNeighborCard: View {
    let neighbor: ZapNeighborSnapshot
    /// `false` = chaîne précédente (chevron haut).
    let upcoming: Bool

    var body: some View {
        HStack(spacing: 16) {
            Text(upcoming ? "▼" : "▲")
                .font(Theme.font(ZapBannerMetrics.css(28), .semibold))
                .foregroundStyle(Theme.gray300)
                .frame(width: 32)
            if let number = neighbor.number {
                Text(number)
                    .font(Theme.font(ZapBannerMetrics.css(30), .bold))
                    .foregroundStyle(Theme.gray300)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 72, alignment: .leading)
            }
            ChannelLogo(channel: neighbor.logo, targetSize: ZapBannerMetrics.neighborLogo)
                .frame(width: ZapBannerMetrics.neighborLogo.width, height: ZapBannerMetrics.neighborLogo.height)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(neighbor.name)
                    .font(Theme.font(ZapBannerMetrics.css(26), .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let program = neighbor.program, !program.isEmpty {
                    Text(program)
                        .font(Theme.font(ZapBannerMetrics.css(24)))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: ZapBannerMetrics.neighborWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ZapBannerMetrics.neighborRadius, style: .continuous)
                .fill(Theme.background.opacity(0.88))
        )
    }
}
