import EnglobeDCore
import SwiftUI

extension PlayerChrome {
    func performSkip(_ delta: Double) {
        guard let activation = chromeActivation else { return }
        model.skip(delta)
        guard !model.isLive else { return }
        let now = Date()
        let accumulated = SkipAccumulator.accumulating(current: skipAcc, delta: delta, now: now)
        skipAcc = accumulated
        skipBadgeVisible = accumulated.totalSeconds != 0
        skipBadgeHideTask?.cancel()
        skipBadgeHideTask = Task {
            try? await Task.sleep(for: .seconds(SkipAccumulator.window))
            guard !Task.isCancelled, activation == chromeActivation, skipAcc == accumulated,
                  !accumulated.isVisible(at: Date()) else { return }
            withAnimation(EnglobedDesign.animation(reduceMotion: reduceMotion)) {
                skipBadgeVisible = false
            }
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, activation == chromeActivation, skipAcc == accumulated else { return }
            if !accumulated.isVisible(at: Date()) {
                skipAcc = nil
                skipBadgeHideTask = nil
            }
        }
    }

    @ViewBuilder
    var skipBadgeOverlay: some View {
        if let acc = skipAcc, acc.totalSeconds != 0, !model.isLive {
            SkipBadgeView(totalSeconds: acc.totalSeconds)
                .opacity(skipBadgeVisible ? 1 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, shown ? 240 : EnglobedDesign.pageVerticalMargin)
                .allowsHitTesting(false)
                .animation(EnglobedDesign.animation(reduceMotion: reduceMotion), value: skipBadgeVisible)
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
            .font(EnglobedDesign.font(.headline, .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, EnglobedDesign.space24)
            .padding(.vertical, EnglobedDesign.space16)
            .background(EnglobedDesign.opaqueSurface, in: Capsule())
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
                        .font(EnglobedDesign.font(.caption1, .medium))
                        .monospacedDigit()
                        .foregroundStyle(EnglobedDesign.secondaryText)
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
