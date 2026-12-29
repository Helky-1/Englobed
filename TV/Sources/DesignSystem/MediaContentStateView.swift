import EnglobeDCore
import SwiftUI

struct MediaContentStateView<Content: View>: View {
    let phase: ContentPhase
    let loadingKind: MediaLoadingView.Kind
    let emptySystemImage: String
    let emptyMessage: String
    let errorMessage: String?
    let offlineMessage: String
    let retryTitle: String
    let onRetry: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        phase: ContentPhase,
        loadingKind: MediaLoadingView.Kind,
        emptySystemImage: String,
        emptyMessage: String,
        errorMessage: String? = nil,
        offlineMessage: String = L("You're offline. Check the network and try again."),
        retryTitle: String = L("Try again"),
        onRetry: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.phase = phase
        self.loadingKind = loadingKind
        self.emptySystemImage = emptySystemImage
        self.emptyMessage = emptyMessage
        self.errorMessage = errorMessage
        self.offlineMessage = offlineMessage
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.content = content
    }

    var body: some View {
        Group {
            switch phase {
            case .content:
                content()
            case .loading:
                MediaLoadingView(kind: loadingKind)
            case .empty:
                MediaEmptyStateView(systemImage: emptySystemImage, title: emptyMessage)
            case .error:
                MediaErrorView(
                    message: errorMessage ?? L("Something went wrong."),
                    retryTitle: retryTitle,
                    onRetry: onRetry
                )
            case .offline:
                MediaErrorView(
                    message: offlineMessage,
                    retryTitle: retryTitle,
                    onRetry: onRetry,
                    systemImage: "wifi.slash"
                )
            }
        }
        .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: phase)
    }
}
