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
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
                Text(L("Clear statistics data?"))
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                Text(L("Removes Music listening history and favorites used by statistics and mixes. YouTube history, queues and playlists are kept."))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if failed {
                    Text(L("Couldn't clear statistics data. Try again."))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: EnglobedTheme.Design.space16) {
                    Button(L("Cancel"), role: .cancel) {
                        guard !isClearing else { return }
                        onClose()
                    }
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .glass))
                    .focused($focusedButton, equals: .cancel)
                    Button(L("Clear"), role: .destructive) {
                        clear()
                    }
                    .font(EnglobedTheme.Design.font(.body, .semibold))
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.vertical, EnglobedTheme.Design.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .destructive))
                    .focused($focusedButton, equals: .clear)
                    .disabled(isClearing)
                }
                .focusSection()
                if isClearing {
                    ProgressView()
                        .tint(EnglobedTheme.Design.accent)
                        .progressViewStyle(.circular)
                        .accessibilityLabel(Text(L("Clear")))
                }
            }
            .padding(EnglobedTheme.Design.space40)
            .frame(maxWidth: 760)
            .background(
                EnglobedTheme.Design.opaqueSurface,
                in: .rect(cornerRadius: EnglobedTheme.Design.panelRadius)
            )
            .overlay {
                RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous)
                    .stroke(EnglobedTheme.Design.border, lineWidth: 1)
            }
        }
        .foregroundStyle(EnglobedTheme.Design.primaryText)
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
