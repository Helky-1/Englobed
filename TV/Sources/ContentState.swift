import EnglobeDCore
import Network
import Observation
import SwiftUI

/// Reachabilité réseau légère (hors ligne) — pas de secrets.
@Observable
@MainActor
final class NetworkReachability {
    static let shared = NetworkReachability()

    private(set) var isOnline = true

    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private let queue = DispatchQueue(label: "englobed.reachability")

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
/// `Skeleton` custom (Accueil) ou `EmptyView` → grille générique — plus d’`AnyView`.
struct ContentStateView<Content: View, Skeleton: View>: View {
    let phase: ContentPhase
    var errorMessage: String? = nil
    var emptyMessage: String = L("Nothing here yet.")
    var offlineMessage: String = L("You're offline. Check the network and try again.")
    var retryTitle: String = L("Try again")
    var onRetry: (() -> Void)? = nil
    var skeletonCount: Int = 6
    var skeletonStyle: ContentSkeletonStyle = .poster
    private let usesCustomSkeleton: Bool
    @ViewBuilder private var loadingSkeleton: () -> Skeleton
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isShellPlaceActive) private var placeActive
    @Namespace private var scope
    @FocusState private var retryFocused: Bool
    /// Squelette différé : pas de flash si le contenu arrive vite (cache chaud).
    @State private var skeletonVisible = false

    init(
        phase: ContentPhase,
        errorMessage: String? = nil,
        emptyMessage: String = L("Nothing here yet."),
        offlineMessage: String = L("You're offline. Check the network and try again."),
        retryTitle: String = L("Try again"),
        onRetry: (() -> Void)? = nil,
        skeletonCount: Int = 6,
        skeletonStyle: ContentSkeletonStyle = .poster,
        @ViewBuilder content: @escaping () -> Content
    ) where Skeleton == EmptyView {
        self.phase = phase
        self.errorMessage = errorMessage
        self.emptyMessage = emptyMessage
        self.offlineMessage = offlineMessage
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.skeletonCount = skeletonCount
        self.skeletonStyle = skeletonStyle
        self.usesCustomSkeleton = false
        self.loadingSkeleton = { EmptyView() }
        self.content = content
    }

    init(
        phase: ContentPhase,
        errorMessage: String? = nil,
        emptyMessage: String = L("Nothing here yet."),
        offlineMessage: String = L("You're offline. Check the network and try again."),
        retryTitle: String = L("Try again"),
        onRetry: (() -> Void)? = nil,
        skeletonCount: Int = 6,
        skeletonStyle: ContentSkeletonStyle = .poster,
        @ViewBuilder loadingSkeleton: @escaping () -> Skeleton,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.phase = phase
        self.errorMessage = errorMessage
        self.emptyMessage = emptyMessage
        self.offlineMessage = offlineMessage
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.skeletonCount = skeletonCount
        self.skeletonStyle = skeletonStyle
        self.usesCustomSkeleton = true
        self.loadingSkeleton = loadingSkeleton
        self.content = content
    }

    var body: some View {
        ZStack {
            switch phase {
            case .content:
                content()
                    .transition(.opacity)
            case .loading:
                if skeletonVisible {
                    Group {
                        if usesCustomSkeleton {
                            loadingSkeleton()
                        } else {
                            ContentSkeletonGrid(count: skeletonCount, style: skeletonStyle)
                        }
                    }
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
        .task(id: "\(phase)|\(placeActive)") {
            await updateSkeletonVisibility()
        }
        .onChange(of: phase) { _, new in
            if new == .error || new == .offline {
                retryFocused = placeActive
            } else {
                retryFocused = false
            }
        }
        .onChange(of: placeActive) { _, active in
            if active && (phase == .error || phase == .offline) {
                retryFocused = true
            }
        }
        .onAppear {
            if phase == .error || phase == .offline {
                retryFocused = placeActive
            }
        }
    }

    @MainActor
    private func updateSkeletonVisibility() async {
        guard placeActive, phase == .loading else {
            skeletonVisible = false
            return
        }
        if reduceMotion {
            skeletonVisible = true
            return
        }
        skeletonVisible = false
        try? await Task.sleep(for: .milliseconds(Motion.skeletonDelayMs))
        guard !Task.isCancelled, placeActive, phase == .loading else { return }
        skeletonVisible = true
    }

    @ViewBuilder
    private func statusMessage(_ text: String, showRetry: Bool) -> some View {
        VStack(spacing: EnglobedDesign.space24) {
            Text(text)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
            if showRetry, let onRetry {
                Button(retryTitle, action: onRetry)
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
                    .focused($retryFocused)
                    .prefersDefaultFocus(true, in: scope)
            } else {
                Color.clear.frame(height: 1)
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
    }

    @ViewBuilder
    private var skeletonCell: some View {
        switch style {
        case .poster:
            RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                .fill(EnglobedDesign.skeletonSurface)
                .aspectRatio(2 / 3, contentMode: .fit)
        case .wide:
            RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                .fill(EnglobedDesign.skeletonSurface)
                .frame(height: Theme.px(140))
        case .channel:
            RoundedRectangle(cornerRadius: Theme.px(10), style: .continuous)
                .fill(EnglobedDesign.skeletonSurface)
                .aspectRatio(16 / 10, contentMode: .fit)
        }
    }
}

/// Fondu léger sur une carte squelette. Inerte si Réduire les animations est actif.
struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var slide = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(
                            colors: [.clear, Color.white.opacity(0.16), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: geo.size.width * 0.55)
                        .offset(x: slide ? geo.size.width : -geo.size.width * 0.55)
                    }
                    .allowsHitTesting(false)
                }
            }
            .clipShape(.rect(cornerRadius: Theme.px(8)))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Motion.linear(1.35).repeatForever(autoreverses: false)) {
                    slide = true
                }
            }
    }
}

extension View {
    func shimmer() -> some View { modifier(Shimmer()) }
}

/// Rangée squelette : même titre, espacement et hauteur de carte que `ItemRow` / `WideRow`.
/// `title == nil` : barre grise (manifestes encore inconnus). Les cartes ne prennent pas le focus.
struct SkeletonRow: View {
    @Environment(\.cardChrome) private var chrome
    var title: String?
    var wide: Bool
    var cardWidth: CGFloat? = nil
    var titleSpacing: CGFloat = EnglobedTheme.Design.space24
    var verticalPadding: CGFloat = EnglobedTheme.Design.space24
    var usesShelfPadding = false

    private var cardCount: Int {
        wide ? 4 : PosterLink.columnCount(chrome.posterSize)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: titleSpacing) {
            Group {
                if let title {
                    SectionHeader(title)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(EnglobedDesign.skeletonSurface)
                        .frame(width: 240, height: 38)
                }
            }
            HStack(alignment: .top, spacing: EnglobedTheme.Design.columnSpacing) {
                ForEach(0..<cardCount, id: \.self) { _ in
                    EnglobedSkeletonView(
                        style: wide ? .videoCard : .poster,
                        width: cardWidth ?? (wide
                            ? EnglobedTheme.Design.gridWidth4
                            : PosterLink.width(chrome.posterSize))
                    )
                }
            }
            .padding(.vertical, usesShelfPadding ? verticalPadding : 0)
        }
        .padding(.vertical, usesShelfPadding ? 0 : verticalPadding)
        .accessibilityHidden(true)
    }
}

struct HomeCatalogSkeletonList: View {
    var placeholders: [HomeCatalogPlaceholder]
    var wideCardWidth: CGFloat? = nil
    var posterWidth: CGFloat? = nil
    var rowSpacing: CGFloat = EnglobedTheme.Design.rowSpacing
    var titleSpacing: CGFloat = EnglobedTheme.Design.space24
    var verticalPadding: CGFloat = EnglobedTheme.Design.space24
    var usesShelfPadding = false

    var body: some View {
        VStack(alignment: .leading, spacing: rowSpacing) {
            if placeholders.isEmpty {
                ForEach(0..<3, id: \.self) { _ in
                    SkeletonRow(
                        title: nil,
                        wide: false,
                        cardWidth: posterWidth,
                        titleSpacing: titleSpacing,
                        verticalPadding: verticalPadding,
                        usesShelfPadding: usesShelfPadding
                    )
                }
            } else {
                ForEach(placeholders) { slot in
                    SkeletonRow(
                        title: slot.title,
                        wide: slot.wide,
                        cardWidth: cardWidth(for: slot.wide),
                        titleSpacing: titleSpacing,
                        verticalPadding: verticalPadding,
                        usesShelfPadding: usesShelfPadding
                    )
                }
            }
        }
        .padding(.bottom, EnglobedTheme.Design.space24)
    }

    private func cardWidth(for wide: Bool) -> CGFloat? {
        if wide { return wideCardWidth }
        return posterWidth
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
