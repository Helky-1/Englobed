import SwiftUI

struct MusicRoadmapStateView: View {
    let state: MusicNowPlayingStateView.State
    let focus: FocusState<MusicNowPlayingFocus?>.Binding
    let retry: () -> Void
    let message: String?

    var body: some View {
        switch state {
        case .loading:
            stateRow(title: L("Loading Music…"), systemImage: nil, isLoading: true)
        case .empty:
            stateRow(title: L("No tracks to show."), systemImage: "music.note", isLoading: false)
        case .failed:
            stateRow(
                title: message ?? L("This YouTube video didn't play."),
                systemImage: "exclamationmark.triangle",
                isLoading: false
            )
        }
    }

    private func stateRow(title: String, systemImage: String?, isLoading: Bool) -> some View {
        ListRow(
            title: title,
            systemImage: systemImage,
            isLoading: isLoading,
            action: retry
        )
        .focused(focus, equals: .retry)
        .accessibilityLabel(Text(isLoading ? L("Retry") : title))
        .frame(maxWidth: 800)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
