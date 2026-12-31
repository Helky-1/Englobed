import EnglobeDCore
import SwiftUI

struct PrimaryPlayButton: View {
    let label: String
    let accessibilityLabel: String
    var progress: Double? = nil
    var remainingTime: String? = nil
    var isEnabled = true
    var onFocusChange: ((Bool) -> Void)? = nil
    let action: () -> Void

    private var resolvedAccessibilityLabel: String {
        PlayButtonInfoBuilder.accessibilityLabel(base: accessibilityLabel, remainingTime: remainingTime)
    }

    var body: some View {
        Button(action: action) {
            Focused(content: { _ in
                HStack(spacing: EnglobedDesign.space24) {
                    Image(systemName: "play.fill")
                        .font(EnglobedDesign.icon(32, .bold))
                    Text(label)
                        .font(EnglobedDesign.font(.body, .bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: false, vertical: true)
                    if let progress {
                        RefonteProgressBar(
                            progress: progress,
                            height: 10,
                            trackColor: EnglobedDesign.progressTrack,
                            fillColor: EnglobedDesign.accent
                        )
                        .frame(width: 130)
                    }
                    if let remainingTime {
                        Text(remainingTime)
                            .font(EnglobedDesign.font(.body, .bold))
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 38)
                .frame(minHeight: 84)
            }, onFocusChange: onFocusChange)
        }
        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .glass, showsBorder: false))
        .disabled(!isEnabled)
        .accessibilityLabel(resolvedAccessibilityLabel)
        .accessibilityValue(Text(PlayButtonInfoBuilder.accessibilityPercentText(progress) ?? ""))
    }
}

#if DEBUG
#Preview("Avec progression") {
    PrimaryPlayButton(
        label: RefonteDemoData.resume,
        accessibilityLabel: RefonteDemoData.play,
        progress: 0.35,
        remainingTime: RefonteDemoData.remaining,
        action: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Lecture simple") {
    PrimaryPlayButton(label: RefonteDemoData.play, accessibilityLabel: RefonteDemoData.play, action: {})
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Indisponible") {
    PrimaryPlayButton(
        label: RefonteDemoData.resume,
        accessibilityLabel: RefonteDemoData.play,
        progress: 0.35,
        remainingTime: RefonteDemoData.remaining,
        isEnabled: false,
        action: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}
#endif
