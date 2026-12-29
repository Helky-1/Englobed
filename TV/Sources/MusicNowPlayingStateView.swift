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
        VStack(spacing: EnglobedDesign.space24) {
            switch state {
            case .loading:
                ProgressView()
                    .tint(EnglobedDesign.accent)
                    .scaleEffect(1.4)
                Text(L("Loading Music…"))
                    .font(EnglobedDesign.font(.headline, .semibold))
                    .foregroundStyle(EnglobedDesign.secondaryText)
            case .empty:
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("No tracks to show.")
                )
            case .failed:
                Image(systemName: "exclamationmark.triangle")
                    .font(EnglobedDesign.icon(48))
                    .foregroundStyle(EnglobedDesign.error)
                    .accessibilityHidden(true)
                Text(message ?? L("This YouTube video didn't play."))
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 720)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L("Retry"), action: retry)
                    .font(EnglobedDesign.font(.body, .semibold))
                    .padding(.horizontal, EnglobedDesign.space24)
                    .padding(.vertical, EnglobedDesign.space8)
                    .buttonStyle(
                        RefonteCommandButtonStyle(
                            shape: .capsule,
                            appearance: .prominent,
                            showsBorder: false
                        )
                    )
                    .focused(focus, equals: .retry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, EnglobedDesign.pageMargin)
        .padding(.vertical, EnglobedDesign.sectionSpacing)
        .focusSection()
    }
}
