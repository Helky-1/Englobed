import SwiftUI
import YouTubeMusicKit

struct MusicStatisticsClearPanel: View {
    let onClose: () -> Void

    @State private var localData = YouTubeLocalDataCenter.shared
    @State private var isClearing = false
    @State private var failed = false
    @State private var clearTask: Task<Void, Never>?
    @FocusState private var focusedButton: PanelFocus?

    private enum PanelFocus: Hashable {
        case cancel
        case clear
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                Text(L("Clear statistics data?"))
                    .font(EnglobedDesign.font(.headline, .bold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                Text(L("Removes Music listening history and favorites used by statistics and mixes. YouTube history, queues and playlists are kept."))
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if failed {
                    Text(L("Couldn't clear statistics data. Try again."))
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: EnglobedDesign.space16) {
                    Button(L("Cancel"), role: .cancel) {
                        guard !isClearing else { return }
                        onClose()
                    }
                    .font(EnglobedDesign.font(.body, .semibold))
                    .padding(.horizontal, EnglobedDesign.space24)
                    .padding(.vertical, EnglobedDesign.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .plain))
                    .focused($focusedButton, equals: .cancel)
                    Button(L("Clear"), role: .destructive) {
                        clear()
                    }
                    .font(EnglobedDesign.font(.body, .semibold))
                    .padding(.horizontal, EnglobedDesign.space24)
                    .padding(.vertical, EnglobedDesign.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .destructive))
                    .focused($focusedButton, equals: .clear)
                    .disabled(isClearing)
                }
                .focusSection()
                if isClearing {
                    ProgressView()
                        .tint(EnglobedDesign.accent)
                        .progressViewStyle(.circular)
                        .accessibilityLabel(Text(L("Clear")))
                }
            }
            .padding(EnglobedDesign.space40)
            .frame(maxWidth: 760)
            .background(
                EnglobedDesign.opaqueSurface,
                in: .rect(cornerRadius: EnglobedDesign.panelRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius, style: .continuous)
                    .stroke(EnglobedDesign.border, lineWidth: 1)
            }
        }
        .foregroundStyle(EnglobedDesign.primaryText)
        .defaultFocus($focusedButton, .cancel)
        .onExitCommand {
            guard !isClearing else { return }
            onClose()
        }
        .onDisappear { clearTask?.cancel() }
    }

    private func clear() {
        guard !isClearing else { return }
        isClearing = true
        failed = false
        clearTask = Task { @MainActor in
            await localData.load()
            guard !Task.isCancelled else { return }
            guard localData.isLoaded else {
                isClearing = false
                clearTask = nil
                failed = true
                return
            }
            let write = localData.clearMusicStatisticsSources()
            await write.value
            guard !Task.isCancelled else { return }
            isClearing = false
            clearTask = nil
            if localData.lastOperationFailed {
                failed = true
            } else {
                onClose()
            }
        }
    }
}
