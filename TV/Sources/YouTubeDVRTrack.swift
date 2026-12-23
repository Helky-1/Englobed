import SwiftUI

struct YouTubeDVRTrack: View {
    @Bindable var state: PlayerLiveState
    let focused: Bool
    let skip: (Double) -> Void
    let step: Double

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
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(Theme.ring).frame(width: geometry.size.width * CGFloat(share))
                Circle()
                    .fill(.white)
                    .frame(width: Theme.px(14), height: Theme.px(14))
                    .offset(x: geometry.size.width * CGFloat(share) - Theme.px(7))
                    .opacity(focused ? 1 : 0)
            }
            .frame(height: focused ? Theme.px(8) : Theme.px(4))
            .frame(maxHeight: .infinity)
        }
        .frame(height: Theme.px(16))
        .animation(Motion.ease(Motion.fast), value: focused)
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
