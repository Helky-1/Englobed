import EnglobeDCore
import SwiftUI

extension PlayerChrome {
    func performSkip(_ delta: Double) {
        model.skip(delta)
        guard !model.isLive else { return }
        let now = Date()
        skipAcc = SkipAccumulator.accumulating(current: skipAcc, delta: delta, now: now)
        skipBadgeVisible = skipAcc.map { $0.totalSeconds != 0 } ?? false
        skipBadgeHideTask?.cancel()
        skipBadgeHideTask = Task {
            try? await Task.sleep(for: .seconds(SkipAccumulator.window))
            guard !Task.isCancelled else { return }
            guard let latest = skipAcc, !latest.isVisible(at: Date()) else { return }
            withAnimation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion)) {
                skipBadgeVisible = false
            }
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            if !(skipAcc?.isVisible(at: Date()) ?? false) {
                skipAcc = nil
            }
        }
    }

    @ViewBuilder
    var skipBadgeOverlay: some View {
        if let acc = skipAcc, acc.totalSeconds != 0, !model.isLive {
            SkipBadgeView(totalSeconds: acc.totalSeconds)
                .opacity(skipBadgeVisible ? 1 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, shown ? 240 : EnglobedTheme.Design.pageVerticalMargin)
                .allowsHitTesting(false)
                .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: skipBadgeVisible)
        }
    }
}

struct SkipBadgeView: View {
    let totalSeconds: Double

    private var wholeSeconds: Int {
        Int(totalSeconds.rounded())
    }

    private var label: String {
        let n = abs(wholeSeconds)
        let sign = wholeSeconds >= 0 ? "+" : "−"
        return "\(sign)\(n) s"
    }

    private var symbol: String {
        wholeSeconds >= 0 ? "goforward" : "gobackward"
    }

    var body: some View {
        Label(label, systemImage: symbol)
            .font(EnglobedTheme.Design.font(.headline, .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .padding(.vertical, EnglobedTheme.Design.space16)
            .background(EnglobedTheme.Design.opaqueSurface, in: Capsule())
            .accessibilityLabel(Text(label))
    }
}

struct PlayerEndsAtLabel: View {
    let clock: PlayerClock
    let formatTime: (Date) -> String

    @State private var remaining: Double = 0

    var body: some View {
        TimelineView(.everyMinute) { context in
            Group {
                if let end = PlaybackEndTime.endDate(remainingSeconds: remaining, now: context.date) {
                    Text(L("Se termine à %@", formatTime(end)))
                        .font(EnglobedTheme.Design.font(.caption1, .medium))
                        .monospacedDigit()
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                }
            }
            .onAppear { snapshotRemaining() }
            .onChange(of: context.date) { _, _ in snapshotRemaining() }
        }
    }

    private func snapshotRemaining() {
        remaining = max(clock.duration - clock.position, 0)
    }
}
