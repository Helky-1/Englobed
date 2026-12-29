import SwiftUI

struct PrimaryPlayButton: View {
    let accessibilityLabel: String
    var progress: Double? = nil
    var remainingTime: String? = nil
    var isEnabled = true
    var onFocusChange: ((Bool) -> Void)? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Focused(content: { _ in
                HStack(spacing: EnglobedTheme.Design.space24) {
                    Image(systemName: "play.fill")
                        .font(EnglobedTheme.Design.icon(32, .bold))
                    if let progress {
                        RefonteProgressBar(
                            progress: progress,
                            height: 10,
                            trackColor: Color(red: 198 / 255, green: 201 / 255, blue: 206 / 255),
                            fillColor: EnglobedTheme.Design.ink
                        )
                        .frame(width: 130)
                    }
                    if let remainingTime {
                        Text(remainingTime)
                            .font(EnglobedTheme.Design.font(.body, .bold))
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 38)
                .frame(minHeight: 84)
            }, onFocusChange: onFocusChange)
        }
        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent, showsBorder: false))
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(remainingTime ?? "")
    }
}

#if DEBUG
#Preview("Avec progression") {
    PrimaryPlayButton(
        accessibilityLabel: RefonteDemoData.play,
        progress: 0.35,
        remainingTime: RefonteDemoData.remaining,
        action: {}
    )
    .padding()
    .background(EnglobedTheme.Design.background)
}

#Preview("Lecture simple") {
    PrimaryPlayButton(accessibilityLabel: RefonteDemoData.play, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    PrimaryPlayButton(
        accessibilityLabel: RefonteDemoData.play,
        progress: 0.35,
        remainingTime: RefonteDemoData.remaining,
        isEnabled: false,
        action: {}
    )
    .padding()
    .background(EnglobedTheme.Design.background)
}
#endif
