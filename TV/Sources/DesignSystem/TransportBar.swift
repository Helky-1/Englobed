import SwiftUI

struct TransportBar: View {
    enum Control: Hashable {
        case play
    }

    let playLabel: String
    let pauseLabel: String
    let previousLabel: String
    let nextLabel: String
    let shuffleLabel: String
    let queueLabel: String
    let moreLabel: String
    var isPlaying = false
    var isShuffling = false
    var isEnabled = true
    let onShuffle: () -> Void
    let onPrevious: () -> Void
    let onPlayPause: () -> Void
    let onNext: () -> Void
    let onQueue: () -> Void
    let onMore: () -> Void

    @FocusState private var focusedControl: Control?

    var body: some View {
        ZStack {
            Color.clear.englobedGlass(shape: Capsule())
            HStack(spacing: 26) {
                CircleGlassButton(
                    label: shuffleLabel,
                    systemImage: "shuffle",
                    appearance: .plain,
                    size: 68,
                    isSelected: isShuffling,
                    action: onShuffle
                )
                CircleGlassButton(
                    label: previousLabel,
                    systemImage: "backward.fill",
                    appearance: .plain,
                    size: 68,
                    action: onPrevious
                )
                CircleGlassButton(
                    label: isPlaying ? pauseLabel : playLabel,
                    systemImage: isPlaying ? "pause.fill" : "play.fill",
                    appearance: .prominent,
                    size: 80,
                    action: onPlayPause
                )
                .focused($focusedControl, equals: .play)
                CircleGlassButton(
                    label: nextLabel,
                    systemImage: "forward.fill",
                    appearance: .plain,
                    size: 68,
                    action: onNext
                )
                CircleGlassButton(
                    label: queueLabel,
                    systemImage: "list.bullet",
                    appearance: .plain,
                    size: 68,
                    action: onQueue
                )
                CircleGlassButton(
                    label: moreLabel,
                    systemImage: "ellipsis",
                    appearance: .plain,
                    size: 68,
                    action: onMore
                )
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 10)
        }
        .disabled(!isEnabled)
        .defaultFocus($focusedControl, .play)
        .focusSection()
    }
}

#if DEBUG
private func refontePreviewTransport(
    isPlaying: Bool = false,
    isShuffling: Bool = false,
    isEnabled: Bool = true
) -> TransportBar {
    TransportBar(
        playLabel: RefonteDemoData.play,
        pauseLabel: RefonteDemoData.pause,
        previousLabel: RefonteDemoData.previous,
        nextLabel: RefonteDemoData.next,
        shuffleLabel: RefonteDemoData.shuffle,
        queueLabel: RefonteDemoData.queue,
        moreLabel: RefonteDemoData.more,
        isPlaying: isPlaying,
        isShuffling: isShuffling,
        isEnabled: isEnabled,
        onShuffle: {},
        onPrevious: {},
        onPlayPause: {},
        onNext: {},
        onQueue: {},
        onMore: {}
    )
}

#Preview("Pause") {
    refontePreviewTransport(isPlaying: true)
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Lecture et aléatoire") {
    refontePreviewTransport(isShuffling: true)
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    refontePreviewTransport(isEnabled: false)
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
