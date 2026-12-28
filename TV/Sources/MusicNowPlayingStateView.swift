import SwiftUI

struct MusicNowPlayingStateView: View {
    enum State {
        case loading
        case empty
        case failed
    }

    let state: State
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let retry: () -> Void
    var message: String? = nil

    var body: some View {
        VStack(spacing: MediaTheme.cardSpacing) {
            switch state {
            case .loading:
                ProgressView()
                    .tint(MediaTheme.accent)
                    .scaleEffect(1.4)
                Text(L("Loading Music…"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textSecondary)
            case .empty:
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("No tracks to show.")
                )
            case .failed:
                Image(systemName: "exclamationmark.triangle")
                    .font(MediaTheme.mediaSymbol(48))
                    .foregroundStyle(MediaTheme.error)
                    .accessibilityHidden(true)
                Text(message ?? L("This YouTube video didn't play."))
                    .font(MediaTheme.font(.body))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 720)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L("Retry"), action: retry)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .focused(focus, equals: .retry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, MediaTheme.pageMargin)
        .padding(.vertical, MediaTheme.sectionSpacing)
        .focusSection()
    }
}
