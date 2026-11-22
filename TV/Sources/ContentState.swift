import EnglobeDCore
import Network
import SwiftUI

/// Reachabilité réseau légère (hors ligne) — pas de secrets.
@MainActor
final class NetworkReachability: ObservableObject {
    static let shared = NetworkReachability()

    @Published private(set) var isOnline = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "englobed.reachability")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isOnline = path.status == .satisfied
            }
        }
        monitor.start(queue: queue)
    }
}

/// Vue réutilisable pour les 4 états d’écran de données (+ squelettes).
struct ContentStateView<Content: View>: View {
    let phase: ContentPhase
    var errorMessage: String? = nil
    var emptyMessage: String = L("Nothing here yet.")
    var offlineMessage: String = L("You're offline. Check the network and try again.")
    var retryTitle: String = L("Try again")
    var onRetry: (() -> Void)? = nil
    var skeletonCount: Int = 6
    var skeletonStyle: ContentSkeletonStyle = .poster
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var scope
    @FocusState private var retryFocused: Bool
    /// Squelette différé : pas de flash si le contenu arrive vite (cache chaud).
    @State private var skeletonVisible = false

    var body: some View {
        ZStack {
            switch phase {
            case .content:
                content()
                    .transition(.opacity)
            case .loading:
                if skeletonVisible {
                    ContentSkeletonGrid(count: skeletonCount, style: skeletonStyle)
                        .transition(.opacity)
                }
            case .empty:
                statusMessage(emptyMessage, showRetry: false)
                    .transition(.opacity)
            case .error:
                statusMessage(errorMessage ?? L("Something went wrong."), showRetry: true)
                    .transition(.opacity)
            case .offline:
                statusMessage(offlineMessage, showRetry: true)
                    .transition(.opacity)
            }
        }
        .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: phase)
        .animation(Motion.ease(Motion.fast), value: skeletonVisible)
        .focusScope(scope)
        .task(id: phase) {
            await updateSkeletonVisibility()
        }
        .onChange(of: phase) { _, new in
            if new == .error || new == .offline {
                retryFocused = true
            }
        }
        .onAppear {
            if phase == .error || phase == .offline {
                retryFocused = true
            }
        }
    }

    @MainActor
    private func updateSkeletonVisibility() async {
        guard phase == .loading else {
            skeletonVisible = false
            return
        }
        if reduceMotion {
            skeletonVisible = true
            return
        }
        skeletonVisible = false
        try? await Task.sleep(for: .milliseconds(Motion.skeletonDelayMs))
        guard !Task.isCancelled, phase == .loading else { return }
        skeletonVisible = true
    }

    @ViewBuilder
    private func statusMessage(_ text: String, showRetry: Bool) -> some View {
        VStack(spacing: Theme.px(16)) {
            Text(text)
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .multilineTextAlignment(.center)
                .frame(maxWidth: Theme.px(560))
            if showRetry, let onRetry {
                Button(retryTitle, action: onRetry)
                    .buttonStyle(SoftPillStyle())
                    .focused($retryFocused)
                    .prefersDefaultFocus(true, in: scope)
            } else {
                Color.clear.frame(height: 1).focusable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, Theme.px(120))
        .focusSection()
    }
}

enum ContentSkeletonStyle {
    case poster
    case wide
    case channel
}

struct ContentSkeletonGrid: View {
    var count: Int = 6
    var style: ContentSkeletonStyle = .poster

    private var columns: [GridItem] {
        switch style {
        case .poster:
            return Array(repeating: GridItem(.flexible(), spacing: Theme.px(16)), count: 6)
        case .wide:
            return [GridItem(.flexible())]
        case .channel:
            return Array(repeating: GridItem(.flexible(), spacing: Theme.px(12)), count: 4)
        }
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.px(16)) {
            ForEach(0..<count, id: \.self) { _ in
                skeletonCell
            }
        }
        .pagePadding()
        .padding(.top, Theme.px(24))
        .redacted(reason: .placeholder)
        .focusable()
    }

    @ViewBuilder
    private var skeletonCell: some View {
        switch style {
        case .poster:
            RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                .fill(Theme.gray800)
                .aspectRatio(2 / 3, contentMode: .fit)
        case .wide:
            RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                .fill(Theme.gray800)
                .frame(height: Theme.px(140))
        case .channel:
            RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                .fill(Theme.gray800)
                .aspectRatio(16 / 10, contentMode: .fit)
        }
    }
}

/// Helper pour brancher `ContentPhaseResolver` depuis les vues.
enum ScreenContentState {
    static func phase(
        isOffline: Bool,
        hasContent: Bool,
        isLoading: Bool,
        error: String?
    ) -> ContentPhase {
        ContentPhaseResolver.resolve(
            isOffline: isOffline,
            hasContent: hasContent,
            isLoading: isLoading,
            hasError: error != nil
        )
    }
}
