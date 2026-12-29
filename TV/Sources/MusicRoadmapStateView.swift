import SwiftUI

struct MusicRoadmapStateView: View {
    let state: MusicNowPlayingStateView.State
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let retry: () -> Void
    let message: String?

    var body: some View {
        switch state {
        case .loading:
            MusicLoadingNotice(title: L("Loading Music…"), showsProgress: true)
                .frame(maxWidth: 800)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            EnglobedMessageStateView(
                kind: .empty,
                message: L("No tracks to show."),
                systemImage: "music.note"
            )
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ListRow(
                title: message ?? L("This YouTube video didn't play."),
                systemImage: "exclamationmark.triangle",
                action: retry
            )
            .focused(focus, equals: .retry)
            .accessibilityLabel(Text(L("Retry")))
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
