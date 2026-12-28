import EnglobeDCore
import SwiftUI

struct EnglobedContentStateView<Content: View, Skeleton: View>: View {
    let phase: ContentPhase
    let hasCachedContent: Bool
    let emptyMessage: String
    let emptyActionTitle: String?
    let emptyAction: (() -> Void)?
    let errorMessage: String
    let offlineMessage: String
    let retryTitle: String
    let onRetry: (() -> Void)?
    @ViewBuilder let skeleton: () -> Skeleton
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        phase: ContentPhase,
        hasCachedContent: Bool = false,
        emptyMessage: String,
        emptyActionTitle: String? = nil,
        emptyAction: (() -> Void)? = nil,
        errorMessage: String,
        offlineMessage: String,
        retryTitle: String,
        onRetry: (() -> Void)? = nil,
        @ViewBuilder skeleton: @escaping () -> Skeleton,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.phase = phase
        self.hasCachedContent = hasCachedContent
        self.emptyMessage = emptyMessage
        self.emptyActionTitle = emptyActionTitle
        self.emptyAction = emptyAction
        self.errorMessage = errorMessage
        self.offlineMessage = offlineMessage
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.skeleton = skeleton
        self.content = content
    }

    var body: some View {
        stateBody
            .animation(
                EnglobedTheme.Design.animation(reduceMotion: reduceMotion, duration: EnglobedTheme.Design.fadeBase),
                value: phase
            )
    }

    @ViewBuilder
    private var stateBody: some View {
        switch phase {
        case .content:
            content()
        case .loading:
            skeleton()
        case .empty:
            EnglobedMessageStateView(
                kind: .empty,
                message: emptyMessage,
                actionTitle: emptyActionTitle,
                onAction: emptyAction
            )
        case .error:
            EnglobedMessageStateView(
                kind: .error,
                message: errorMessage,
                actionTitle: retryTitle,
                onAction: onRetry
            )
        case .offline:
            if hasCachedContent {
                VStack(spacing: 0) {
                    EnglobedOfflineBanner(
                        message: offlineMessage,
                        actionTitle: retryTitle,
                        onAction: onRetry
                    )
                    content()
                }
            } else {
                EnglobedMessageStateView(
                    kind: .offline,
                    message: offlineMessage,
                    actionTitle: retryTitle,
                    onAction: onRetry
                )
            }
        }
    }
}

#if DEBUG
private func refontePreviewState(
    _ phase: ContentPhase,
    hasCachedContent: Bool = false
) -> some View {
    EnglobedContentStateView(
        phase: phase,
        hasCachedContent: hasCachedContent,
        emptyMessage: RefonteDemoData.empty,
        emptyActionTitle: RefonteDemoData.retry,
        emptyAction: {},
        errorMessage: RefonteDemoData.error,
        offlineMessage: RefonteDemoData.offline,
        retryTitle: RefonteDemoData.retry,
        onRetry: {},
        skeleton: { EnglobedSkeletonView(style: .videoCard) },
        content: {
            MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, action: {})
        }
    )
    .background(EnglobedTheme.Design.background)
}

#Preview("Contenu") { refontePreviewState(.content).padding() }
#Preview("Chargement") { refontePreviewState(.loading).padding() }
#Preview("Vide") { refontePreviewState(.empty) }
#Preview("Erreur") { refontePreviewState(.error) }
#Preview("Hors ligne") { refontePreviewState(.offline) }
#Preview("Cache hors ligne") { refontePreviewState(.offline, hasCachedContent: true).padding() }
#endif
