import SwiftUI

struct MusicRoadmapStateView: View {
    let state: MusicNowPlayingStateView.State
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let retry: () -> Void
    let message: String?

    var body: some View {
        switch state {
        case .loading:
            HStack(spacing: EnglobedTheme.Design.space16) {
                ProgressView()
                    .tint(EnglobedTheme.Design.accent)
                Text(L("Loading Music…"))
                    .font(EnglobedTheme.Design.font(.headline, .semibold))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            EnglobedMessageStateView(kind: .empty, message: L("No tracks to show."))
        case .failed:
            ListRow(
                title: message ?? L("This YouTube video didn't play."),
                systemImage: "exclamationmark.triangle",
                action: retry
            )
            .focused(focus, equals: .retry)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
