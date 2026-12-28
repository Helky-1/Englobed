import SwiftUI

struct YouTubeDVRTrack: View {
    @Bindable var state: PlayerLiveState
    let focused: Bool
    let skip: (Double) -> Void
    let step: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let range = state.range,
               range.lowerBound.isFinite,
               range.upperBound.isFinite,
               range.upperBound > range.lowerBound {
                track(in: range)
            } else {
                EmptyView()
            }
        }
    }

    private func track(in range: ClosedRange<Double>) -> some View {
        let span = range.upperBound - range.lowerBound
        let position = min(max(state.position, range.lowerBound), range.upperBound)
        let share = (position - range.lowerBound) / span
        return GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.30))
                Capsule()
                    .fill(EnglobedTheme.Design.primaryText)
                    .frame(width: geometry.size.width * CGFloat(share))
                Circle()
                    .fill(EnglobedTheme.Design.primaryText)
                    .frame(width: 14, height: 14)
                    .offset(x: geometry.size.width * CGFloat(share) - 7)
                    .opacity(focused ? 1 : 0)
            }
            .frame(height: 12)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
        .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: focused)
        .accessibilityElement()
        .accessibilityLabel(Text(L("YouTube DVR timeline")))
        .accessibilityValue(Text(L("%@ behind the live edge", MediaFormat.clock(seconds: state.behindLiveSeconds))))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: skip(step)
            case .decrement: skip(-step)
            @unknown default: break
            }
        }
    }
}
