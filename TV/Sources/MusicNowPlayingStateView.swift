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
        VStack(spacing: EnglobedTheme.Design.space24) {
            switch state {
            case .loading:
                ProgressView()
                    .tint(EnglobedTheme.Design.accent)
                    .scaleEffect(1.4)
                Text(L("Loading Music…"))
                    .font(EnglobedTheme.Design.font(.headline, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
            case .empty:
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("No tracks to show.")
                )
            case .failed:
                Image(systemName: "exclamationmark.triangle")
                    .font(EnglobedTheme.Design.icon(48))
                    .foregroundStyle(EnglobedTheme.Design.error)
                    .accessibilityHidden(true)
                Text(message ?? L("This YouTube video didn't play."))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 720)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L("Retry"), action: retry)
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    .focused(focus, equals: .retry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, EnglobedTheme.Design.pageMargin)
        .padding(.vertical, EnglobedTheme.Design.sectionSpacing)
        .focusSection()
    }
}
