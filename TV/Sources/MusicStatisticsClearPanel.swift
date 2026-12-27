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
            VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
                Text(L("Clear statistics data?"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                Text(L("Removes Music listening history and favorites used by statistics and mixes. YouTube history, queues and playlists are kept."))
                    .font(MediaTheme.font(.body))
                    .foregroundStyle(MediaTheme.textSecondary)
                    .multilineTextAlignment(.leading)
                if failed {
                    Text(L("Couldn't clear statistics data. Try again."))
                        .font(MediaTheme.font(.metadata))
                        .foregroundStyle(MediaTheme.error)
                }
                HStack(spacing: MediaTheme.contentSpacing) {
                    Button(L("Cancel"), role: .cancel) {
                        guard !isClearing else { return }
                        onClose()
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .focused($focusedButton, equals: .cancel)
                    Button(L("Clear"), role: .destructive) {
                        clear()
                    }
                    .buttonStyle(MediaButtonStyle(kind: .primary))
                    .focused($focusedButton, equals: .clear)
                    .disabled(isClearing)
                }
                .focusSection()
                if isClearing {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .accessibilityLabel(Text(L("Clear")))
                }
            }
            .padding(MediaTheme.contentSpacing * 2)
            .frame(maxWidth: 620)
            .background(MediaTheme.surface, in: .rect(cornerRadius: MediaTheme.rowCornerRadius))
        }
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
