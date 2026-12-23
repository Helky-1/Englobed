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
        VStack(spacing: Theme.px(20)) {
            switch state {
            case .loading:
                ProgressView()
                Text(L("Loading Music…"))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray300)
            case .empty:
                Text(L("No tracks to show."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
            case .failed:
                Text(message ?? L("This YouTube video didn't play."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray300)
                    .multilineTextAlignment(.center)
                Button(L("Retry"), action: retry)
                    .buttonStyle(SoftPillStyle())
                    .focused(focus, equals: .retry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Theme.px(40))
        .focusSection()
    }
}
