import EnglobeDCore
import SwiftUI

// MARK: - Skip badge (±N s cumulé)

extension PlayerChrome {
    /// Saut ±step + badge cumulé (hors live).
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
            withAnimation(Motion.ease(Motion.base)) {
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
                .padding(.bottom, shown ? Theme.px(168) : Theme.px(56))
                .allowsHitTesting(false)
                .animation(Motion.ease(Motion.base), value: skipBadgeVisible)
        }
    }
}

/// Capsule « +30 s » / « −20 s » au centre bas — visible même contrôles masqués.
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
            .font(Theme.font(Theme.lg, .semibold))
            .monospacedDigit()
            .padding(.horizontal, Theme.px(18))
            .padding(.vertical, Theme.px(10))
            .background(.black.opacity(0.65), in: Capsule())
            .accessibilityLabel(Text(label))
    }
}

/// Heure de fin — cadence `TimelineView(.everyMinute)`, sans abonnement au tick horloge.
struct PlayerEndsAtLabel: View {
    let clock: PlayerClock
    let formatTime: (Date) -> String

    @State private var remaining: Double = 0

    var body: some View {
        TimelineView(.everyMinute) { context in
            Group {
                if let end = PlaybackEndTime.endDate(remainingSeconds: remaining, now: context.date) {
                    Text(L("Se termine à %@", formatTime(end)))
                        .font(Theme.font(Theme.sm, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.gray200)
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
